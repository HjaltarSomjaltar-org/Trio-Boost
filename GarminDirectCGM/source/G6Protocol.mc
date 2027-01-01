// Read-only protocol subset based on the MIT-licensed G6SensorKit pinned in Trio.
// See LICENSE-G6SensorKit.txt. No session, calibration, reset or dosing opcodes.
import Toybox.Lang;
using Toybox.Cryptography;
using Toybox.Time;
using Toybox.Application;
using Toybox.Complications;

(:background)
module DirectProtocol {
    function id() {
        var v = Application.Properties.getValue("transmitterId");
        return v == null ? "" : v.toUpper();
    }
    // Missing setting after an upgrade also means scan-only.
    function scanOnly() { return Application.Properties.getValue("scanOnly")!=false; }
    function slot() { return Application.Properties.getValue("slot"); }
    function configured() {
        var v = id();
        if (v.length() != 6 || (slot() != 1 && slot() != 3)) { return false; }
        var chars = v.toCharArray();
        for (var i = 0; i < chars.size(); i++) {
            var c = chars[i].toNumber();
            if (!(c >= 48 && c <= 57) && !(c >= 65 && c <= 90)) { return false; }
        }
        return true;
    }
    function u16(d, i) { return d[i] | (d[i+1] << 8); }
    function u32(d, i) {
        return d[i].toLong() + 256l * d[i+1] + 65536l * d[i+2] + 16777216l * d[i+3];
    }
    function crc(data, count) {
        var n = 0;
        for (var i = 0; i < count; i++) {
            n = n ^ (data[i] << 8);
            for (var j = 0; j < 8; j++) {
                n = ((n << 1) ^ ((n & 0x8000) != 0 ? 0x1021 : 0)) & 0xffff;
            }
        }
        return n;
    }
    function checked(d) { return d.size() >= 3 && crc(d, d.size()-2) == u16(d,d.size()-2); }
    function command(op) {
        // Only transmitter clock and glucose read requests may reach control.
        if (op != 0x24 && op != 0x4e) { return null; }
        var d = [0]b; d[0] = op;
        var c = crc(d,1);
        d.add(c & 255); d.add((c >> 8) & 255);
        return d;
    }
    function hash(block) {
        var chars = ("00"+id()+"00"+id()).toCharArray();
        var key = []b;
        for (var i = 0; i < chars.size(); i++) { key.add(chars[i].toNumber()); }
        var data = []b; data.addAll(block); data.addAll(block);
        var cipher = new Cryptography.Cipher({:algorithm=>Cryptography.CIPHER_AES128,
            :mode=>Cryptography.MODE_ECB,:key=>key});
        return cipher.encrypt(data).slice(0,8);
    }
    function same(a,b) {
        if (a.size() != b.size()) { return false; }
        for (var i = 0; i < a.size(); i++) { if(a[i]!=b[i]) { return false; } }
        return true;
    }
    function clock(d) {
        if (d.size()!=16 || d[0]!=0x25 || !checked(d) || (d[1]!=0 && d[1]!=0x81)) { return null; }
        var t = u32(d,2); var start = u32(d,6);
        if (start==4294967295l || start>t) { return null; }
        return {"clock"=>t,"start"=>start,"received"=>Time.now().value().toLong()};
    }
    function glucose(d, anchor) {
        if (anchor==null || d.size()!=16 || d[0]!=0x4f || !checked(d)) { return null; }
        if (d[1]!=0 && d[1]!=0x81) { return null; }
        // Conservative initial beta: only normal sensor state, not calibration-required.
        if (d[12]!=6) { return null; }
        var ts = u32(d,6); var raw = u16(d,10);
        if ((raw & 0xf000)!=0 || raw<39 || raw>401 || ts<anchor["start"] || ts>anchor["clock"]+2) { return null; }
        var time = anchor["received"]-(anchor["clock"]-ts);
        var now = Time.now().value().toLong();
        if (time>now+2 || now-time>600) { return null; }
        var trend = d[13]; if (trend>127) { trend-=256; }
        return {"id"=>id(),"slot"=>slot(),"time"=>time,"dexTime"=>ts,
                "session"=>anchor["start"],"bg"=>raw,"trend"=>(trend==127 || trend==-128)?null:trend,
                "batteryLow"=>d[1]==0x81};
    }
}

(:background)
module DirectStore {
    function matches(row) {
        return row!=null && row["id"].equals(DirectProtocol.id()) && row["slot"]==DirectProtocol.slot();
    }
    function latest() {
        var d=Application.Storage.getValue("lastSample");
        return matches(d)?d:null;
    }
    function setStatus(s) { Application.Storage.setValue("status",s); }
    function status() {
        var s=Application.Storage.getValue("status");
        return s==null?"Not connected":s;
    }
    function publish(row) {
        // One atomic private complication with source, true timestamp, BG, trend.
        // Consumer must validate timestamp & source; not a dosing feed.
        var payload="v1|invalid";
        if(row!=null) {
            var trend=row["trend"]==null?"na":row["trend"].format("%d");
            payload="v1|g6|"+row["time"].format("%d")+"|"+row["bg"].format("%d")+"|"+trend;
        }
        try { Complications.updateComplication(0,{:value=>payload}); } catch(e) {}
    }
    function reject(reason) {
        setStatus(reason);
        Application.Storage.setValue("valid",false);
        publish(null);
    }
    function record(row) {
        var old=latest();
        if(old!=null && row["session"]==old["session"] && row["dexTime"]<=old["dexTime"]) {
            if(row["dexTime"]==old["dexTime"] && row["bg"]==old["bg"] && row["trend"]==old["trend"] &&
                Time.now().value().toLong()-old["time"]<=600) {
                Application.Storage.setValue("valid",true); setStatus("Waiting for new reading"); publish(old); return true;
            }
            reject("Duplicate or older sample"); return false;
        }
        var rows=Application.Storage.getValue("history");
        if(rows==null || old==null) { rows=[]; }
        var kept=[];
        for(var i=0;i<rows.size();i++) {
            if(row["time"]-rows[i][0]<=21600 && rows[i][0]<row["time"]) { kept.add(rows[i]); }
        }
        kept.add([row["time"],row["bg"]]); if(kept.size()>72) { kept=kept.slice(kept.size()-72,kept.size()); }
        Application.Storage.setValue("history",kept);
        Application.Storage.setValue("lastSample",row);
        Application.Storage.setValue("valid",true);
        setStatus("Direct G6");
        publish(row);
        return true;
    }
    function fresh(row) {
        if(!matches(row) || Application.Storage.getValue("valid")!=true) {return false;}
        var age=Time.now().value().toLong()-row["time"];
        return age>=0 && age<=600;
    }
}
