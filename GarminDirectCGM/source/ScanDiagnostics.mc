// Receive-only advertisement inspection; never registers a GATT profile,
// connects, pairs, bonds, writes to a characteristic, or publishes glucose.
import Toybox.Lang;
using Toybox.BluetoothLowEnergy as Ble;

class ScanDiagnostics extends Ble.BleDelegate {
    var active=false; var reports=0; var unnamed=0; var dexNames=0;
    var serviceHits=0; var unnamedServiceHits=0; var targetHits=0;
    var rssi=null; var status="Ready"; var callback;
    var advertId;
    // Aggregate diagnostics only; never retain raw bytes or device names.
    var rawPresent=0; var rawEmpty=0; var uuidPresent=0; var uuidErrors=0;
    var nameErrors=0; var rawErrors=0; var rssiErrors=0; var distinctErrors=0;
    var bestRssi=null; var seen=[]; var uniqueCount=0; var uniqueOverflow=false;
    const MAX_SEEN=24;
    function initialize(done) {
        BleDelegate.initialize();
        callback=done;
        advertId=Ble.stringToUuid("0000FEBC-0000-1000-8000-00805F9B34FB");
    }
    function start() {
        active=true; status="Starting scan";
        try {
            Ble.setDelegate(self);
            Ble.setScanState(Ble.SCAN_STATE_SCANNING);
        } catch(e) {finish("Scan unavailable");}
    }
    function cancel() {finish("Stopped");}
    function timeout() {finish("Scan complete");}
    function finish(reason) {
        if(!active){return;}
        active=false;status=reason;
        seen=[]; // Release all temporary scan-result references.
        try{Ble.setScanState(Ble.SCAN_STATE_OFF);}catch(e){}
        try{Ble.setDelegate(null);}catch(e){}
        callback.invoke(null);
    }
    function onScanStateChange(state,result) as Void {
        if(!active){return;}
        if(result!=Ble.STATUS_SUCCESS){finish("BLE error "+result.format("%d"));return;}
        if(state==Ble.SCAN_STATE_SCANNING){status="Scanning";}
        else if(state==Ble.SCAN_STATE_OFF){finish("Scan ended by system");}
    }
    function onScanResults(results) as Void {
        if(!active){return;}
        var r=results.next();
        while(r!=null) {
            if(reports<999999){reports+=1;}
            inspectReport(r);
            var name=null;
            try {name=r.getDeviceName();}catch(e){nameErrors+=1;}
            var isNamed=name!=null && name.length()>0;
            var isDex=isNamed && name.length()>=6 && name.substring(0,6).toUpper().equals("DEXCOM");
            if(!isNamed && unnamed<999999){unnamed+=1;}
            if(isDex && dexNames<999999){dexNames+=1;}
            var hasService=false; var hasAnyUuid=false;
            try {
                var it=r.getServiceUuids();
                if(it!=null){
                    var u=it.next();
                    while(u!=null){hasAnyUuid=true;if(u.equals(advertId)){hasService=true;}u=it.next();}
                }
            }catch(e){uuidErrors+=1;}
            if(hasAnyUuid){uuidPresent+=1;}
            if(hasService){if(serviceHits<999999){serviceHits+=1;}if(!isNamed && unnamedServiceHits<999999){unnamedServiceHits+=1;}}
            var id=DirectProtocol.id();
            // The suffix identifies a candidate only, never a verified identity.
            if(isDex && name.length()>=8 && id.length()==6 &&
                name.substring(name.length()-2,name.length()).toUpper().equals(id.substring(4,6))){
                if(targetHits<999999){targetHits+=1;}
                try{rssi=r.getRssi();}catch(e){rssiErrors+=1;}
            }
            r=results.next();
        }
    }
    // Inspect only availability/length, not payload contents.
    // These are general BLE diagnostics, not a transmitter identity check.
    function inspectReport(r) {
        try {
            var raw=r.getRawData();
            if(raw!=null && raw.size()>0){rawPresent+=1;}else{rawEmpty+=1;}
        }catch(e){rawErrors+=1;}
        try {
            var strength=r.getRssi();
            if(strength!=null && (bestRssi==null || strength>bestRssi)){bestRssi=strength;}
        }catch(e){rssiErrors+=1;}
        // Bounded in-memory count; rotating addresses can affect this estimate.
        try {
            for(var i=0;i<seen.size();i++){
                if(r.isSameDevice(seen[i])){return;}
            }
            if(seen.size()<MAX_SEEN){seen.add(r);uniqueCount+=1;}
            else{uniqueOverflow=true;}
        }catch(e){distinctErrors+=1;}
    }
    function otherErrors() {return nameErrors+rawErrors+rssiErrors+distinctErrors;}
}
