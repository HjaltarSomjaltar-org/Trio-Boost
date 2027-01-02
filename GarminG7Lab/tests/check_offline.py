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
    def test_only_ble_permission(self):
        manifest=ET.parse(ROOT/'manifest.xml')
        self.assertEqual([x.attrib['id'] for x in manifest.findall('.//{*}uses-permission')],['BluetoothLowEnergy'])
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
    def test_fixture_only(self):
        bench=(ROOT/'source/BenchView.mc').read_text()
        for forbidden in ('requestWrite','requestBond','getPairedDevices','Application.Storage','Communications','FEBC','Dexcom','CGM'):
            self.assertNotIn(forbidden,bench)
        self.assertIn('d14af680-8435-46ce-a2d9-530cbd330001',bench)
        self.assertIn('d14af680-8435-46ce-a2d9-530cbd330002',bench)
        self.assertIn('if(bytesEqual(id.toByteArray(),fixtureBytes))',bench)
        self.assertIn('if(state==6){confirmFixture();return;}',bench)
        self.assertIn('if(state!=6 || candidate==null || !selected || stopAck!=1)',bench)
        self.assertIn('var expected=[66,71,55,81,52,50];',bench)
        self.assertIn('if(fixtureNameMatches("BGTP") || fixtureNameMatches("BG7Q43") || fixtureNameMatches(null))',bench)
        self.assertIn('target.getService(serviceId)',bench)
        self.assertIn('bytesEqual(ch.getUuid().toByteArray(),valueBytes)',bench)
        self.assertIn('if(hasFixtureBytes(item.getRawData())){rawMatch++;}',bench)
        self.assertIn('rx++;',bench)
        self.assertEqual(bench.count('Ble.pairDevice('),1)
        self.assertIn('candidate=item;',bench)
        self.assertIn('Ble.pairDevice(candidate)',bench)
        self.assertIn('Ble.unpairDevice(target)',bench)
        self.assertIn('>45000',bench)
    def test_bounded_fixture_lifecycle(self):
        bench=(ROOT/'source/BenchView.mc').read_text()
        app=(ROOT/'source/LabApp.mc').read_text()
        self.assertIn('if(state==4){hideCount++;return;}',bench)
        self.assertIn('if(state==4){showCount++;tick();}',bench)
        self.assertIn('if(viewHidden || closing){return;}',bench)
        self.assertIn('if(state!=4){if(handle!=null){Ble.unpairDevice(handle);}return;}',bench)
        self.assertIn('function onBack() as Boolean{view.cancel();return false;}',bench)
        self.assertIn('bench.shutdown()',app)
        self.assertLess(bench.index('if(elapsed(started)>45000)'),bench.index('if(viewHidden || closing){return;}'))
if __name__=='__main__': unittest.main()
