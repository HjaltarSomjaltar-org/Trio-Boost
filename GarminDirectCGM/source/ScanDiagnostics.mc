// Receive-only advertisement inspection; never registers a GATT profile,
// connects, pairs, bonds, writes to a characteristic, or publishes glucose.
import Toybox.Lang;
using Toybox.BluetoothLowEnergy as Ble;

class ScanDiagnostics extends Ble.BleDelegate {
    var active=false; var reports=0; var unnamed=0; var dexNames=0;
    var serviceHits=0; var unnamedServiceHits=0; var targetHits=0;
    var rssi=null; var status="Ready"; var callback;
    var advertId;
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
        try{Ble.setScanState(Ble.SCAN_STATE_OFF);}catch(e){}
        try{Ble.setDelegate(null);}catch(e){}
        callback.invoke(null);
    }
    function onScanStateChange(state,result) as Void {
        if(!active){return;}
        if(result!=Ble.STATUS_SUCCESS){finish("BLE error "+result.format("%d"));return;}
        if(state==Ble.SCAN_STATE_SCANNING){status="Scanning";}
    }
    function onScanResults(results) as Void {
        if(!active){return;}
        var r=results.next();
        while(r!=null) {
            if(reports<999999){reports+=1;}
            var name=r.getDeviceName();
            var isNamed=name!=null && name.length()>0;
            var isDex=isNamed && name.length()>=6 && name.substring(0,6).toUpper().equals("DEXCOM");
            if(!isNamed && unnamed<999999){unnamed+=1;}
            if(isDex && dexNames<999999){dexNames+=1;}
            var hasService=false;
            try {
                var it=r.getServiceUuids();
                if(it!=null){
                    var u=it.next();
                    while(u!=null){if(u.equals(advertId)){hasService=true;}u=it.next();}
                }
            }catch(e){}
            if(hasService){if(serviceHits<999999){serviceHits+=1;}if(!isNamed && unnamedServiceHits<999999){unnamedServiceHits+=1;}}
            var id=DirectProtocol.id();
            // The suffix identifies a candidate only, never a verified identity.
            if(isDex && name.length()>=8 && id.length()==6 &&
                name.substring(name.length()-2,name.length()).toUpper().equals(id.substring(4,6))){
                if(targetHits<999999){targetHits+=1;}rssi=r.getRssi();
            }
            r=results.next();
        }
    }
}
