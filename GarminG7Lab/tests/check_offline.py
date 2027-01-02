"""Structural isolation checks; not device or clinical validation."""
from pathlib import Path
import unittest
import xml.etree.ElementTree as ET
ROOT=Path(__file__).resolve().parents[1]
class OfflineOnly(unittest.TestCase):
    def test_no_device_or_data_access(self):
        code=(ROOT/'source/LabApp.mc').read_text()
        for forbidden in ('BluetoothLowEnergy','pairDevice','Communications','Application.Storage','Complications','requestWrite','requestRead','System.println','Background'):
            self.assertNotIn(forbidden,code)
        self.assertIn('KEY_PAIR_ELLIPTIC_CURVE_SECP256R1',code)
        self.assertIn('KEY_AGREEMENT_ECDH',code)
        self.assertEqual(code.count('generateSecret()'),2)
    def test_no_permissions(self):
        manifest=ET.parse(ROOT/'manifest.xml')
        self.assertEqual(len(manifest.findall('.//{*}uses-permission')),0)
if __name__=='__main__': unittest.main()
