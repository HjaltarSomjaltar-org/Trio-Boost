"""Structural isolation checks; not device or clinical validation."""
from pathlib import Path
import unittest
import hashlib
import hmac
import re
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
    def test_existing_app_identity_and_increased_version(self):
        new=ET.parse(ROOT/'manifest.xml').getroot().find('{*}application')
        old=ET.parse(ROOT.parent/'GarminDirectCGM/manifest.xml').getroot().find('{*}application')
        self.assertEqual(new.attrib['id'],old.attrib['id'])
        version=lambda app: tuple(map(int,app.attrib['version'].split('.')))
        self.assertGreater(version(new),version(old))
    def test_public_known_answer_fixtures(self):
        code=(ROOT/'source/LabApp.mc').read_text()
        vectors=re.findall(r'var expected=\[([^\]]+)\]b;',code)
        got=[bytes(int(x,16) for x in v.split(',')) for v in vectors]
        self.assertEqual(got,[hashlib.sha256(b'abc').digest(),hmac.new(bytes([11])*20,b'Hi There',hashlib.sha256).digest()])
    def test_buffer_scope_and_version(self):
        code=(ROOT/'source/LabApp.mc').read_text()
        self.assertIn('input.slice(offset,end)',code)
        self.assertIn('count==13 && sameBytes(input,output)',code)
        app=ET.parse(ROOT/'manifest.xml').getroot().find('{*}application')
        self.assertIn('v'+app.attrib['version']+' | OFFLINE',code)
if __name__=='__main__': unittest.main()
