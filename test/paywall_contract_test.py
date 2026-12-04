"""Financial/action contract for the offline Qonversion design candidate."""
import json
import re
import unittest
from pathlib import Path
ROOT = Path(__file__).resolve().parents[1]

def nodes(value):
    if isinstance(value, dict):
        yield value
        for child in value.values(): yield from nodes(child)
    elif isinstance(value,list):
        for child in value: yield from nodes(child)

class PaywallContract(unittest.TestCase):
    def setUp(self):
        self.original = json.loads((ROOT/'design/qonversion/baseline.json').read_text())
        self.draft = json.loads((ROOT/'design/qonversion/draft.json').read_text())
        self.config = json.loads(self.draft['configs'])

    def test_all_actions_product_attributes_and_order_are_unchanged(self):
        def contract(config):
            return [{k:v for k,v in n.items() if k=='attributes' or 'action' in k.lower() or 'product' in k.lower()}
                    for n in nodes(config['pages']) if 'attributes' in n]
        expected = contract(self.original['configs'])
        for item in expected:
            if item.get('attributes',{}).get('id') in ['ia3fq','iwpkc']:
                self.assertEqual(item.get('actionValue'),'annual')
                item['actionValue']='year_premium'
        self.assertEqual(expected,contract(self.config))
        root=self.config['pages'][0]['frames'][0]['component']
        self.assertEqual(root['attributes']['defaultSelectedProduct'],'year_premium')

    def test_prices_and_trial_copy_preserved_for_every_locale(self):
        def localized(config):
            return next(s['records'] for s in config['dataSources'] if s['id']=='localization')
        for before,after in zip(localized(self.original['configs']),localized(self.config)):
            self.assertEqual(before['id'],after['id'])
            for field in ['idi9r','isngk','idb4v','i2s4r','ic4di','ibwo4','iwpkc','i5vyt']:
                self.assertEqual(before.get(field),after.get(field), (before['id'],field))
        placeholders=lambda html: sorted(re.findall(r'\{\{products\.[^}]+\}\}',html))
        self.assertEqual(placeholders(self.original['content']['EN']),placeholders(self.draft['content']['EN']))

    def test_close_and_restore_still_exist(self):
        actions=[n.get('action') for n in nodes(self.config['pages'])]
        self.assertIn('close',actions); self.assertIn('restore',actions)
        close=next(n for n in nodes(self.config['pages']) if n.get('action')=='close')
        self.assertEqual(close['attributes']['id'],'idgyo')

    def test_snapshot_has_no_project_credentials(self):
        self.assertNotRegex(json.dumps(self.original),r'"(?:prod_key|sandbox_key|access_token|refresh_token|private_key)"\s*:')

if __name__=='__main__': unittest.main()
