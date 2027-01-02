"""Structural safety regression tests, not BLE or clinical validation."""
from pathlib import Path
import re
import unittest
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
def source(name):
    return (ROOT / 'source' / name).read_text()

class ScanIsolation(unittest.TestCase):
    def test_scanner_no_connection_or_data_write(self):
        raw = source('ScanDiagnostics.mc')
        code = re.sub(r'//[^\n]*', '', raw)
        for banned in ('pairDevice', 'registerProfile', 'requestWrite', 'requestRead',
                       'setConnectionStrategy', 'DirectStore', 'Complications', 'Application.Storage',
                       'System.println', 'Communications', 'unpairDevice'):
            self.assertNotIn(banned, code)
        self.assertIn('getDeviceName()', code)
        self.assertIn('getServiceUuids()', code)
        self.assertIn('0000FEBC-0000-1000-8000-00805F9B34FB', code)
        self.assertIn('getRssi()', code)

    def test_aggregate_diagnostics_only(self):
        code = source('ScanDiagnostics.mc')
        self.assertIn('var raw=r.getRawData()', code)
        self.assertIn('raw.size()>0', code)
        self.assertNotRegex(code, r'raw\s*\[')
        self.assertIn('uuidErrors+=1', code)
        self.assertIn('rawErrors+=1', code)
        self.assertIn('r.isSameDevice(seen[i])', code)
        self.assertIn('seen.size()<MAX_SEEN', code)
        self.assertIn('seen=[]; // Release', code)
        self.assertIn('strength>bestRssi', code)
        view = source('DirectView.mc')
        for label in ('Raw ', 'Empty ', 'UUID ', 'Best RSSI ', 'Other err '):
            self.assertIn(label, view)

    def test_foreground_trace_is_observational(self):
        collector = source('G6Collector.mc')
        start = collector.index('    function elapsedMs(')
        end = collector.index('    function intermediateStatus(', start)
        trace = collector[start:end]
        for forbidden in ('Ble.', 'requestWrite', 'requestRead', 'Application.Storage',
                          'DirectStore.', 'DirectProtocol.', 'Complications'):
            self.assertNotIn(forbidden, trace)
        self.assertIn('if(allowBond)', trace)
        self.assertIn('stage=nextStage', trace)
        self.assertIn('traceEnd=System.getTimer();traceReason=reason', collector)
        self.assertIn('traceConnected=true', collector)
        self.assertIn('noteEvent("Descriptor",status)', collector)
        self.assertIn('noteEvent("Write",status)', collector)
        view = source('DirectView.mc')
        self.assertIn('drawBenchTrace(dc)', view)
        self.assertIn('Not for treatment', view)

    def test_foreground_status_is_not_persisted_during_exchange(self):
        collector = source('G6Collector.mc')
        self.assertIn('if(!allowBond){DirectStore.setStatus(message);}', collector)
        self.assertEqual(collector.count('DirectStore.setStatus('), 1)
        self.assertIn('peerVerified=true', collector)
        self.assertIn('authReply=d.size()<3?', collector)
        self.assertIn('Peer ', source('DirectView.mc'))

    def test_safe_defaults_and_background_gates(self):
        properties = ET.parse(ROOT / 'resources/properties.xml').getroot()
        self.assertEqual(properties.find("property[@id='scanOnly']").text, 'true')
        self.assertEqual(properties.find("property[@id='backgroundEnabled']").text, 'false')
        self.assertEqual(properties.find("property[@id='slot']").text, '0')
        self.assertIn('getValue("scanOnly")!=false', source('G6Protocol.mc'))
        app = source('DirectApp.mc')
        self.assertIn('if(!DirectProtocol.scanOnly() &&', app)
        self.assertIn('if(DirectProtocol.scanOnly() ||', app)
        collector = source('G6Collector.mc')
        self.assertIn('if(DirectProtocol.scanOnly() || !DirectProtocol.configured())', collector)
        self.assertIn('if(DirectProtocol.scanOnly()){finish("Scan-only enabled",null);return;}', collector)
        view = source('DirectView.mc')
        self.assertIn('new ScanDiagnostics(method(:diagnosticDone))', view)
        self.assertIn('diagnostic.timeout()', view)

if __name__ == '__main__':
    unittest.main()
