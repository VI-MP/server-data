"""Standalone authorized IPv4 loopback QA. Does not use the Inspector host bridge."""
from pathlib import Path
import argparse, json, os, re, shutil, subprocess, sys, time, tomllib
here=Path(__file__).resolve().parent
repo=here.parents[2]
host=repo/'resources'/'vimp-qa-inspector'/'host'
sys.path.insert(0,str(host))
import qa_host_runner as R
p=argparse.ArgumentParser(description=__doc__)
p.add_argument('--server-bin',required=True,type=Path)
p.add_argument('--server-sha256',required=True)
p.add_argument('--proto-dir',required=True,type=Path,help='Own vimp-proto source at Stable v0.3.9 exact checked-out tag')
p.add_argument('--workdir',required=True,type=Path,help='New empty directory (must not exist)')
args=p.parse_args()
server=R.executable(args.server_bin)
if not re.fullmatch(r'[0-9a-fA-F]{64}',args.server_sha256) or R.sha(server)!=args.server_sha256.lower():
    p.error('Server binary hash mismatch')
proto=args.proto_dir.resolve(strict=True)
meta=tomllib.loads((proto/'Cargo.toml').read_text(encoding='utf-8-sig'))
if meta.get('package',{}).get('name')!='vimp-proto' or meta['package'].get('version')!='0.3.9':
    p.error('Expected own pinned vimp-proto 0.3.9 source')
root=args.workdir.resolve()
root.mkdir(parents=True,exist_ok=False)
lab=root/'lab'
res=lab/'resources'
fixture=res/'qa-scope-probe'
fixture.mkdir(parents=True)
for file in ('fxmanifest.lua','server.lua'):
    shutil.copy2(here/file,fixture/file)
shutil.copytree(repo/'resources'/'vimp-qa-inspector',res/'vimp-qa-inspector',
    ignore=shutil.ignore_patterns('host_bridge_runtime','__pycache__','*.pyc'))
probe_dir=root/'probe'
(probe_dir/'src').mkdir(parents=True)
shutil.copy2(here/'main.rs',probe_dir/'src'/'main.rs')
manifest='[package]\nname = "qa-scope-loopback-probe"\nversion = "0.1.0"\nedition = "2021"\n[dependencies]\nvimp-proto = { path = '+json.dumps(str(proto).replace(chr(92),'/'))+' }\n'
(probe_dir/'Cargo.toml').write_text(manifest,encoding='utf-8')
env=R.child_env()
env['CARGO_TARGET_DIR']=str(probe_dir/'target')
env['CARGO_NET_OFFLINE']='true'
cargo=shutil.which('cargo')
if not cargo:p.error('Cargo not available')
with (root/'build.log').open('xb') as buildlog:
    subprocess.run([cargo,'build','--offline','--release'],cwd=probe_dir,env=env,
        stdout=buildlog,stderr=subprocess.STDOUT,stdin=subprocess.DEVNULL,timeout=120,check=True)
probe=R.executable(probe_dir/'target'/'release'/('qa-scope-loopback-probe.exe' if os.name=='nt' else 'qa-scope-loopback-probe'))
result={'case':'QA.EXT.SPECTATE.SCOPE','scope':'actual private loopback UDP player scope; not voice/visual',
    'status':'BLOCKED','server_sha256':R.sha(server),'probe_sha256':R.sha(probe)}
ps=pc=None;fs=[]
def launch(args,name,stdin=False):
 f=(root/(name+'.log')).open('xb',buffering=0);fs.append(f);return R.launch(args,lab,f,keep_stdin=stdin)
def log(name):return (root/(name+'.log')).read_text(encoding='utf-8',errors='replace')
def wait(check,timeout,why,allow_exit=False):
 end=time.monotonic()+timeout
 while time.monotonic()<end:
  if ps and ps.poll() is not None:raise RuntimeError('server exited '+why)
  if pc and pc.poll() is not None and not allow_exit:raise RuntimeError('probe exited '+why+': '+log('probe')[-1500:])
  v=check()
  if v:return v
  time.sleep(.1)
 raise RuntimeError('timeout '+why)
def command(s):
 assert R.owns_listener(ps.pid,port)
 ps.stdin.write((s+'\n').encode('ascii'));ps.stdin.flush()
try:
 port=R.ephemeral_port();target=f'127.0.0.1:{port}';result['target']=target
 cfg=lab/'server.cfg'
 cfg.write_text(f'endpoint_add_udp "{target}"\nset sv_master 0\nset sv_hostname "Private scope QA"\nset sv_maxclients 4\nset vimp_db off\nset vimp_autoreload 0\nset vimp_resources ./resources\nset vimp_qa_inspector 1\nset vimp_qa_profile local-visual\nset vimp_qa_scope_fixture 1\nensure vimp-qa-inspector\nensure qa-scope-probe\n',encoding='utf-8')
 ps=launch([server,'--cfg',cfg,'--bind',target,'--resources',lab/'resources'],'server',True)
 wait(lambda:R.owns_listener(ps.pid,port),18,'owned listener')
 pc=launch([probe,str(port)],'probe')
 m=wait(lambda:re.search(r'^WELCOME (\d+) (\d+) (\d+) (\d+)',log('probe'),re.M),20,'welcome')
 ids=m.groups();assert len(set(ids))==4
 for q in ids:
  command('qa_inspector grant '+q)
  wait(lambda:f'player {q} granted access for 15 minutes' in log('server'),8,'ordinary grant '+q)
 (lab/'grant-ready.txt').write_text(' '.join(ids),encoding='ascii')
 wait(lambda:'ALL_GRANTED' in log('probe'),20,'script permissions')
 result['actual_ordinary_grants']=4;result['phases']=[]
 for phase in ['baseline','watch','bucket','restorebucket','retarget','watchagain','stop','watchleave','targetleft']:
  wait(lambda:f'STAGE {phase}\n' in log('probe'),15,'stage '+phase)
  command('qa_scope_phase '+phase)
  wait(lambda:re.search(r'^.*QA_SCOPE '+phase+r'\s*$',log('server'),re.M),8,'server phase receipt '+phase)
  (lab/'stage-ready.txt').write_text(phase,encoding='ascii')
  witness=wait(lambda:re.search(r'^WITNESS '+phase+r' .*$',log('probe'),re.M),12,'receiver scope '+phase,allow_exit=(phase=='targetleft'))
  result['phases'].append(witness.group(0))
 wait(lambda:pc.poll() is not None,10,'terminal',allow_exit=True)
 if pc.returncode!=0 or 'TERMINAL SCOPE PASS VISUAL_NOT_RUN VOICE_NOT_RUN' not in log('probe'):raise RuntimeError('terminal witness unavailable')
 result.update(status='INCONCLUSIVE',headless_status='PASS',visual_status='NOT_RUN',voice_status='NOT_RUN')
except Exception as e:
 result['reason']=str(e)
finally:
 R.stop_owned(pc);R.stop_owned(ps)
 if ps and ps.stdin:ps.stdin.close()
 for f in fs:f.close()
 result['owned_process_exit']={'probe':pc.poll() if pc else None,'server':ps.poll() if ps else None}
 (root/'summary.json').write_text(json.dumps(result,indent=2),encoding='utf-8')
 print(json.dumps(result,indent=2),flush=True)

if result.get('headless_status')!='PASS':sys.exit(2)
