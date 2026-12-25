import unittest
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

if __name__ == '__main__': unittest.main()
