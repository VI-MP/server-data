import unittest
import json
import re
from pathlib import Path
from audit_coverage import audit

class CoverageTests(unittest.TestCase):
    def test_guide_not_automation(self):
        catalog = [{'id':'F1','group':'On foot'}, {'id':'F2','group':'On foot'}, {'id':'F3','group':'On foot'}]
        result = audit(catalog, {'F1':[{'mode':'guided','runner':'instructions','partial':False}],
                                 'F2':[{'mode':'local','runner':'native sequence','partial':True}],
                                 'F3':[{'mode':'lab','runner':'verified scenario','partial':False}]})
        self.assertEqual(result['counts'], {'complete_declared':1,'partial':1,'missing':1})
        self.assertEqual(result['missing'],['F1'])
        self.assertEqual(result['partial'],['F2'])
    def test_bad_metadata_refused(self):
        catalog=[{'id':'F1','group':'On foot'}]
        for coverage in ({}, {'F1':[{'mode':'local','runner':'','partial':False}]},
                         {'F1':[{'mode':'local','runner':'actual','partial':'false'}]},
                         {'F1':[{'mode':'pretend','runner':'actual','partial':False}]}):
            with self.assertRaises(ValueError): audit(catalog,coverage)

    def test_real_manifest_matches_executable_registry_and_coverage(self):
        root = Path(__file__).resolve().parents[2] / 'resources'
        inspector = root / 'vimp-qa-inspector'
        manifest = json.loads((inspector / 'host/headless_cases.json').read_text(encoding='utf-8'))['cases']
        coverage = json.loads((inspector / 'html/coverage.json').read_text(encoding='utf-8'))
        lua = (root / 'vimp-qa/headless_cases.lua').read_text(encoding='utf-8')
        pairs = re.findall(r'\["([^"]+)"\]\s*=\s*"([^"]+)"', lua)
        self.assertEqual(len(pairs), len(dict(pairs)), 'duplicate Lua recipe ID')
        self.assertEqual(dict(pairs), {k: v['mode'] for k, v in manifest.items()})
        declared = {k for k, routes in coverage.items() if any(r['mode'] == 'headless' for r in routes)}
        self.assertEqual(declared, set(manifest))
        complete = {k for k, routes in coverage.items()
                    if any(r['mode'] == 'headless' and not r['partial'] for r in routes)}
        self.assertEqual(complete, {k for k,v in manifest.items() if v.get('complete_server') is True})
        self.assertTrue(all(manifest[k]['mode'] == 'real_fixture' for k in complete))
        bridge = (inspector / 'host_bridge_server.lua').read_text(encoding='utf-8')
        allowlist = re.search(r'local completeServerCases=\{([^}]+)\}', bridge)
        self.assertIsNotNone(allowlist)
        self.assertEqual(complete, set(re.findall(r"\['([^']+)'\]=true", allowlist.group(1))))

if __name__ == '__main__': unittest.main()
