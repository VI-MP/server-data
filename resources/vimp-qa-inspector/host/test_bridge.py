import json
import os
from pathlib import Path
import secrets
import sys
import tempfile
import time
from types import SimpleNamespace
import unittest
import qa_host_bridge as bridge
import qa_host_runner as runner


class BridgeTests(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory()
        self.root=Path(self.temp.name)
        self.resource=self.root/'resource';self.resource.mkdir()
        self.calls=[]
        self.now=time.time
        self.args=SimpleNamespace(repo='trusted repo',server_bin='trusted server',bot_bin='trusted bot')
        self.b=bridge.Bridge(self.resource,self.root/'evidence',self.args,self.dispatch)

    def tearDown(self):
        self.b.close();self.temp.cleanup()

    def dispatch(self,a):
        self.calls.append(a)
        p=Path(a.out);p.mkdir()
        (p/'result.json').write_text(json.dumps({'schema':1,'case':a.case,'run_id':p.name,
            'headless_status':'PASS','status':'INCONCLUSIVE','visual_status':'NOT_RUN'}))
        return 0

    def request(self,case='F1',nonce=None,custom=None,ready=True,lease=True,session=None):
        n=nonce or secrets.token_hex(16)
        data=custom if custom is not None else json.dumps({'caseId':case,'nonce':n,'session':session or self.b.session})
        (self.b.requests/(n+'.json')).write_text(data,encoding='utf-8')
        if lease:(self.b.requests/(n+'.lease')).write_text(n,encoding='ascii')
        if ready:(self.b.requests/(n+'.ready')).write_text(n,encoding='ascii')
        return n

    def report(self,n):
        return json.loads((self.b.reports/(n+'.json')).read_text())

    def test_success_is_scoped_and_non_replayable(self):
        n=self.request();self.assertTrue(self.b.claim_one())
        self.assertEqual(self.report(n)['headless_status'],'PASS')
        self.assertEqual(self.report(n)['visual_status'],'NOT_RUN')
        self.assertEqual(set(self.report(n)),{'schema','session','nonce','caseId','headless_status','visual_status'})
        a=self.calls[0];self.assertEqual((a.case,a.mode,a.server_bin,a.bot_bin,a.repo),('F1','auto','trusted server','trusted bot','trusted repo'))
        self.assertEqual(Path(a.out).parent,self.b.evidence)
        self.assertFalse(self.b.claim_one());self.assertEqual(len(self.calls),1)
        self.assertFalse(list(self.resource.rglob('result.json')))

    def test_scope_recipe_operator_only_arguments(self):
        self.args.scope_repo="trusted stable source"
        self.args.scope_server_sha256="a"*64
        n=self.request("QA.EXT.SPECTATE.SCOPE");self.assertTrue(self.b.claim_one())
        self.assertEqual(self.report(n)["headless_status"],"PASS")
        self.assertNotIn("complete_server",self.report(n))
        self.assertEqual((self.calls[-1].scope_repo,self.calls[-1].scope_server_sha256),("trusted stable source","a"*64))
        n=secrets.token_hex(16)
        self.request(nonce=n,custom=json.dumps({"caseId":"QA.EXT.SPECTATE.SCOPE","nonce":n,"session":self.b.session,"scope_repo":"forged"}))
        self.assertTrue(self.b.claim_one());self.assertEqual(len(self.calls),1)

    def test_no_start_until_ready(self):
        n=self.request(ready=False);self.assertFalse(self.b.claim_one())
        (self.b.requests/(n+'.ready')).write_text(n)
        self.assertTrue(self.b.claim_one());self.assertEqual(len(self.calls),1)

    def test_ready_write_window_has_no_claim(self):
        n=self.request(ready=False);p=self.b.requests/(n+'.ready');p.write_text(n[:10])
        self.assertFalse(self.b.claim_one());self.assertEqual(self.calls,[])
        p.write_text(n);self.assertTrue(self.b.claim_one());self.assertEqual(self.report(n)['headless_status'],'PASS')

    def test_lease_write_window_does_not_extend_lease(self):
        n=self.request();self.assertTrue(self.b.lease_live(n));last=self.b.last_lease[n]
        (self.b.requests/(n+'.lease')).write_text('')
        self.assertTrue(self.b.lease_live(n));self.assertEqual(last,self.b.last_lease[n])
        self.b.clock=lambda:last+13
        self.assertFalse(self.b.lease_live(n))

    def test_strict_schema_and_manifest(self):
        for case in ('..','unknown','QA.CUSTOM.SHELL'):
            self.request(case=case);self.assertTrue(self.b.claim_one())
        n=secrets.token_hex(16)
        self.request(nonce=n,custom=json.dumps({'caseId':'F1','nonce':n,'session':self.b.session,'cmd':'anything'}));self.assertTrue(self.b.claim_one())
        n=secrets.token_hex(16)
        self.request(nonce=n,custom='{"caseId":"F1","caseId":"F2","nonce":"'+n+'","session":"'+self.b.session+'"}');self.assertTrue(self.b.claim_one())
        self.request(session='0'*32);self.assertTrue(self.b.claim_one())
        self.assertEqual(self.calls,[])

    def test_stale_or_missing_lease_or_ready(self):
        n=self.request(lease=False);self.assertTrue(self.b.claim_one());self.assertEqual(self.report(n)['headless_status'],'ABORTED')
        n=self.request();p=self.b.requests/(n+'.lease');os.utime(p,(time.time()-30,)*2)
        self.assertTrue(self.b.claim_one());self.assertEqual(self.report(n)['headless_status'],'ABORTED')
        n=self.request();p=self.b.requests/(n+'.ready');os.utime(p,(time.time()-30,)*2)
        self.assertTrue(self.b.claim_one());self.assertEqual(self.report(n)['headless_status'],'BLOCKED')
        self.assertEqual(self.calls,[])

    def test_cancel_before_and_during_dispatch_and_next_job(self):
        n=self.request();(self.b.requests/(n+'.cancel')).write_text(n)
        self.assertTrue(self.b.claim_one());self.assertEqual(self.report(n)['headless_status'],'ABORTED');self.assertEqual(self.calls,[])
        n=self.request()
        def cancel(a):
            self.calls.append(a);self.assertFalse(runner.CANCEL_CHECK())
            (self.b.requests/(n+'.cancel')).write_text(n)
            runner.check_cancel();self.fail('cancel did not interrupt')
        self.b.dispatcher=cancel
        self.assertTrue(self.b.claim_one());self.assertEqual(self.report(n)['headless_status'],'ABORTED')
        self.assertFalse(self.b.stopping);self.assertIsNone(runner.CANCEL_CHECK)
        self.b.dispatcher=self.dispatch;n=self.request();self.assertTrue(self.b.claim_one());self.assertEqual(self.report(n)['headless_status'],'PASS')

    def test_lease_expiry_while_running(self):
        n=self.request()
        def expire(a):
            self.calls.append(a);p=self.b.requests/(n+'.lease');os.utime(p,(time.time()-30,)*2)
            runner.check_cancel();self.fail('expired lease did not interrupt')
        self.b.dispatcher=expire;self.assertTrue(self.b.claim_one());self.assertEqual(self.report(n)['headless_status'],'ABORTED')

    def test_wrong_or_visual_result_is_blocked(self):
        def wrong(a):
            self.dispatch(a);p=Path(a.out)/'result.json';r=json.loads(p.read_text());r['case']='F2';r['visual_status']='PASS';p.write_text(json.dumps(r));return 0
        self.b.dispatcher=wrong;n=self.request();self.assertTrue(self.b.claim_one());self.assertEqual(self.report(n)['headless_status'],'BLOCKED')

    def test_complete_case_requires_exact_server_fixture_witness(self):
        # Synthetic result boundary test; real fixture implementation is tested separately.
        def complete(a):
            self.dispatch(a);p=Path(a.out)/'result.json';r=json.loads(p.read_text())
            r.update(status='PASS',complete_server=True,visual_applicable=False,
                     subchecks=[{'status':'PASS','complete_server':True,'evidence':'real-loopback-resource','server_sha256':'a'*64}])
            p.write_text(json.dumps(r));return 0
        self.b.dispatcher=complete
        n=self.request('EXT.SRV.D04');self.assertTrue(self.b.claim_one());self.assertEqual(self.report(n)['headless_status'],'PASS')
        self.assertIs(self.report(n)['complete_server'],True);self.assertEqual(self.report(n)['visual_status'],'NOT_RUN')
        n=self.request('F1');self.assertTrue(self.b.claim_one());self.assertEqual(self.report(n)['headless_status'],'BLOCKED')
        def empty(a):
            complete(a);p=Path(a.out)/'result.json';r=json.loads(p.read_text());r['subchecks']=[];p.write_text(json.dumps(r));return 0
        self.b.dispatcher=empty
        n=self.request('EXT.SRV.D06');self.assertTrue(self.b.claim_one());self.assertEqual(self.report(n)['headless_status'],'BLOCKED')

    def test_session_restart_cancels_old_and_does_not_replay(self):
        n=self.request()
        b2=bridge.Bridge(self.resource,self.root/'evidence',self.args,self.dispatch)
        try:
            self.assertTrue(self.b.cancelled(n));self.assertFalse(self.b.claim_one());self.assertFalse(b2.claim_one());self.assertEqual(self.calls,[])
            self.b.close();self.assertTrue(b2.current_session())
        finally:b2.close()

    @unittest.skipIf(os.name=='nt','POSIX symlink fixture')
    def test_reject_symlink_control(self):
        n=self.request();p=self.b.requests/(n+'.json');target=self.root/'foreign';p.rename(target);p.symlink_to(target)
        self.assertTrue(self.b.claim_one());self.assertEqual(self.calls,[])

    def test_owned_process_is_cancelled(self):
        out=self.root/'child.log';start=time.monotonic();prior=runner.CANCEL_CHECK
        runner.CANCEL_CHECK=lambda: time.monotonic()-start>.15
        try:
            with self.assertRaises(KeyboardInterrupt):
                runner.controlled_run([sys.executable,'-c','import time; time.sleep(30)'],self.root,out,40)
        finally:runner.CANCEL_CHECK=prior
        self.assertLess(time.monotonic()-start,8)

if __name__=='__main__':unittest.main()
