import Toybox.Lang;
using Toybox.Application;
using Toybox.WatchUi;
using Toybox.Graphics;
using Toybox.System;
using Toybox.Activity;
using Toybox.ActivityMonitor;
using Toybox.Time;
using Toybox.Time.Gregorian;
using Toybox.Math;

// 260x260 fenix7, using the native 64-color MIP palette.
// Display only: no change to Trio insulin delivery or the upstream activity transmitter.
class BoostFaceView extends WatchUi.WatchFace {
    var CREAM = 0xFFFFAA; // user-selected neutral foreground
    const TITANIUM = 0xAAAAAA; // approximation of BGTP #C4B89D
    const GOLD = 0xFFAA55;
    const GREEN = 0x55FF55;
    const AMBER = 0xFFAA00;
    const RED = 0xFF5555;
    const BLACK = 0x000000;
    const VC = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;

    function initialize() { WatchFace.initialize(); }
    function onLayout(dc as Graphics.Dc) as Void {}
    function onShow() as Void {}

    // Fixed points are in native Fenix 7 pixels.
    function fontAt(px, bold, fallback) {
        if (Graphics has :getVectorFont) {
            var faces = bold ? ["RobotoCondensedBold", "RobotoBold"] : ["RobotoCondensedRegular", "RobotoRegular"];
            var f = Graphics.getVectorFont({:face => faces, :size => px});
            if (f != null) { return f; }
        }
        return fallback;
    }

    function label(dc, x, y, msg, px, minPx, maxWidth, col, bold, fallback) as Void {
        var f = fontAt(px, bold, fallback);
        var size = px;
        while (dc.getTextWidthInPixels(msg, f) > maxWidth && size > minPx) {
            size -= 1;
            f = fontAt(size, bold, fallback);
        }
        // Never clip a safety/Boost message into a misleading partial statement.
        if (dc.getTextWidthInPixels(msg, f) > maxWidth) {
            f = Graphics.FONT_XTINY;
        }
        if (dc.getTextWidthInPixels(msg, f) > maxWidth) {
            msg = "See Trio";
        }
        dc.setColor(col, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, f, msg, VC);
    }

    function ring(dc, x, y, r, color) as Void {
        // Filled outer/inner circles guarantee a consistent thick hollow 4 px stroke.
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x, y, r);
        dc.setColor(BLACK, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x, y, r - 4);
    }

    function separator(dc, y, inverse) as Void {
        var dir = inverse ? -1 : 1;
        dc.setColor(GOLD, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(1);
        dc.drawLine(13, y + dir * 6, 22, y + dir * 6);
        dc.drawLine(22, y + dir * 6, 29, y);
        dc.drawLine(29, y, 231, y);
        dc.drawLine(231, y, 238, y + dir * 6);
        dc.drawLine(238, y + dir * 6, 247, y + dir * 6);
    }

    // Three intertwined, rotated elongated loops, matching the BGTP gold emblem.
    function emblem(dc, x, y) as Void {
        dc.setColor(GOLD, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);
        for (var k = 0; k < 3; k++) {
            var angle = -Math.PI / 2.0 + k * 2.0 * Math.PI / 3.0;
            var ca = Math.cos(angle);
            var sa = Math.sin(angle);
            var lastX = 0;
            var lastY = 0;
            for (var j = 0; j <= 32; j++) {
                var a = j * 2.0 * Math.PI / 32.0;
                var u = 5.0 + 8.7 * Math.cos(a);
                var v = 4.7 * Math.sin(a);
                var nx = (x + ca * u - sa * v).toNumber();
                var ny = (y + sa * u + ca * v).toNumber();
                if (j > 0) { dc.drawLine(lastX, lastY, nx, ny); }
                lastX = nx; lastY = ny;
            }
        }
        dc.setPenWidth(1);
    }

    function q(channel) as Number {
        return (Math.round(channel / 85.0) * 85.0).toNumber();
    }

    function ramp(val, stops, isInsulin) as Number {
        if (val == null) { return TITANIUM; }
        var x = val.toFloat();
        if (x < stops[0][0]) { x = stops[0][0]; }
        if (x > stops[stops.size()-1][0]) { x = stops[stops.size()-1][0]; }
        for (var i = 1; i < stops.size(); i++) {
            var a = stops[i-1];
            var b = stops[i];
            if (x <= b[0]) {
                var t = (x-a[0]) / (b[0]-a[0]).toFloat();
                var r = q(a[1] + t*(b[1]-a[1]));
                var g = q(a[2] + t*(b[2]-a[2]));
                var blue = q(a[3] + t*(b[3]-a[3]));
                // Preserve visible dark blues on reflective black, even at the high end.
                if (isInsulin && x >= 0 && r == 0 && g < 85) { r = 85; g = 85; }
                return (r << 16) | (g << 8) | blue;
            }
        }
        return TITANIUM;
    }

    function bgColor(v) as Number {
        return ramp(v, [[40,255,0,0],[50,255,35,15],[54,255,55,20],[60,255,95,0],
            [65,255,135,0],[70,255,174,35],[80,190,205,40],[90,65,215,65],
            [120,85,225,75],[150,170,215,30],[180,255,190,0],[250,255,100,0],
            [300,255,40,20],[400,220,20,20]], false);
    }

    function iobColor(v) as Number {
        // Never make negative IOB blue, even with 64-color quantization.
        if (v != null && v < 0 && v > -0.1) { return 0xFFAAAA; }
        return ramp(v, [[-1.5,220,0,0],[-0.5,220,0,0],[-0.3,255,55,45],[-0.1,255,145,135],
            [0,181,233,255],[1,130,202,255],[2,66,181,255],[3,45,130,250],
            [4,34,101,245],[5,25,57,183],[7.3,25,42,165],[9.6,20,27,135]], true);
    }
    function tbrColor(v) as Number {
        return ramp(v, [[0,181,233,255],[1,66,181,255],[2,34,101,245],[3.5,25,57,183]], true);
    }

    function loopColor() as Number {
        var age = BoostData.loopAgeMin();
        if (age < 0) { return TITANIUM; }
        if (age <= 7) { return GREEN; }
        if (age <= 20) { return AMBER; }
        return RED;
    }

    function arrow(dc, x, y, dir, color) as Void {
        var a = 0.0;
        var dbl = false;
        if (dir == null) { label(dc,x,y,"-",12,10,16,color,true,Graphics.FONT_TINY); return; }
        if (dir.equals("DoubleUp")) { a = -90; dbl = true; }
        else if (dir.equals("SingleUp")) { a = -90; }
        else if (dir.equals("FortyFiveUp")) { a = -45; }
        else if (dir.equals("Flat")) { a = 0; }
        else if (dir.equals("FortyFiveDown")) { a = 45; }
        else if (dir.equals("SingleDown")) { a = 90; }
        else if (dir.equals("DoubleDown")) { a = 90; dbl = true; }
        else { label(dc,x,y,"-",12,10,16,color,true,Graphics.FONT_TINY); return; }
        if (dbl) {
            arrowOne(dc, x-5, y, a, 6, color);
            arrowOne(dc, x+5, y, a, 6, color);
        } else { arrowOne(dc, x, y, a, 9, color); }
    }

    function arrowOne(dc, x, y, deg, size, color) as Void {
        var a = deg * Math.PI / 180.0;
        var ca = Math.cos(a); var sa = Math.sin(a);
        var tx = x + size * ca; var ty = y + size * sa;
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);
        dc.drawLine((x-size*ca).toNumber(),(y-size*sa).toNumber(),tx.toNumber(),ty.toNumber());
        dc.drawLine(tx.toNumber(),ty.toNumber(),(tx+size*0.8*Math.cos(a+Math.PI-0.65)).toNumber(),
            (ty+size*0.8*Math.sin(a+Math.PI-0.65)).toNumber());
        dc.drawLine(tx.toNumber(),ty.toNumber(),(tx+size*0.8*Math.cos(a+Math.PI+0.65)).toNumber(),
            (ty+size*0.8*Math.sin(a+Math.PI+0.65)).toNumber());
        dc.setPenWidth(1);
    }

    function boostColor(phase) as Number {
        if (phase == null) { return TITANIUM; }
        // Same semantic differentiation as the iPhone: meal/watching/brakes amber,
        // observing/missing info titanium. No invented treatment status.
        if (phase.equals("No meal seen") || phase.equals("Observing")) { return TITANIUM; }
        return AMBER;
    }
    function doseColor(dose, tone) as Number {
        if (tone != null && tone.equals("limited")) { return AMBER; }
        if (tone != null && tone.equals("raised")) { return 0x55AAFF; }
        if (dose != null && dose.equals("No extra bolus")) { return TITANIUM; }
        return CREAM;
    }
    function value(v, fmt, unit) as String {
        if (v == null) { return "--"; }
        return (fmt.equals("%d") ? v.toNumber().format(fmt) : v.toFloat().format(fmt)) + unit;
    }
    function dateString() as String {
        var info = Gregorian.info(Time.now(), Time.FORMAT_MEDIUM);
        return (info.day_of_week + " " + info.day.format("%d") + " " + info.month).toUpper();
    }
    function drawVitals(dc) as Void {
        var stats = System.getSystemStats();
        var ai = Activity.getActivityInfo();
        var hr = (ai != null) ? ai.currentHeartRate : null;
        var info = ActivityMonitor.getInfo();
        var steps = (info != null) ? info.steps : null;
        var ss = steps == null ? "--" : (steps >= 10000 ? (steps / 1000.0).format("%.1f") + "k" : steps.format("%d"));

        dc.setColor(CREAM, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(51, 226, 3); dc.fillCircle(56, 226, 3);
        dc.fillPolygon([[48,227],[59,227],[54,233]]);
        label(dc,72,228,value(hr,"%d",""),16,11,31,CREAM,true,Graphics.FONT_TINY);

        dc.setColor(GOLD, Graphics.COLOR_TRANSPARENT);
        dc.drawLine(96,219,96,238);
        dc.setColor(CREAM, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(105,225,2); dc.fillRoundedRectangle(103,228,4,6,2);
        dc.fillCircle(112,222,2); dc.fillRoundedRectangle(110,225,4,6,2);
        label(dc,134,228,ss,16,11,36,CREAM,true,Graphics.FONT_TINY);

        dc.setColor(GOLD, Graphics.COLOR_TRANSPARENT);
        dc.drawLine(156,219,156,238);
        dc.setColor(CREAM,Graphics.COLOR_TRANSPARENT);
        dc.drawRectangle(164,224,13,8); dc.fillRectangle(178,226,2,4);
        if (stats.battery != null) {
            var fill = (9 * stats.battery / 100.0).toNumber();
            if (fill > 0) { dc.fillRectangle(166,226,fill,4); }
        }
        var batteryColor = stats.battery == null ? TITANIUM : (stats.battery <= 15 ? RED : (stats.battery <= 30 ? AMBER : CREAM));
        label(dc,196,228,value(stats.battery,"%d","%"),16,11,31,batteryColor,true,Graphics.FONT_TINY);
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        var selected = Application.Properties.getValue("bgtpFontColor");
        CREAM = selected == null ? 0xFFFFAA : selected;
        dc.setColor(CREAM, BLACK); dc.clear();
        // Keep the entire face visible at rest on MIP; no AMOLED-style AOD layout.
        var clock = System.getClockTime();
        label(dc,130,24,dateString(),17,12,166,TITANIUM,true,Graphics.FONT_SMALL);
        emblem(dc,49,53);
        label(dc,145,55,clock.hour.format("%02d")+":"+clock.min.format("%02d"),48,32,152,CREAM,true,Graphics.FONT_NUMBER_MEDIUM);
        separator(dc,81,false);

        var age = BoostData.ageMin();
        var stale = age < 0 || age > 15;
        var bg = BoostData.bg();
        var glucoseCol = stale ? TITANIUM : bgColor(bg);
        label(dc,86,106,BoostData.bgText(),48,34,104,glucoseCol,true,Graphics.FONT_NUMBER_HOT);
        arrow(dc,150,106,stale ? null : BoostData.dir(),glucoseCol);
        label(dc,181,96,BoostData.deltaText(),20,13,43,glucoseCol,true,Graphics.FONT_SMALL);
        label(dc,181,116,age < 0 ? "--" : (age == 0 ? "<1m" : age.format("%d")+"m"),17,11,42, TITANIUM,true,Graphics.FONT_SMALL);
        label(dc,86,132,BoostData.isMmol() ? "mmol/L" : "mg/dL",11,9,83,TITANIUM,false,Graphics.FONT_TINY);
        // Vertical center between the two chamfered section dividers: (81 + 175) / 2.
        ring(dc,225,128,15,loopColor());

        var phase = Application.Storage.getValue("boostPhase");
        var dose = Application.Storage.getValue("boostDose");
        var meal = Application.Storage.getValue("boostMealState");
        var tone = Application.Storage.getValue("boostDoseTone");
        var boostDate = Application.Storage.getValue("boostDate");
        var nowMs = Time.now().value().toLong() * 1000;
        var boostStale = boostDate == null || boostDate > nowMs || (nowMs - boostDate) > 900000;
        if (boostStale) {
            label(dc,125,147,"Boost data unavailable",13,10,184,TITANIUM,true,Graphics.FONT_SMALL);
            label(dc,130,164,"See Trio",12,10,200,TITANIUM,false,Graphics.FONT_TINY);
        } else {
            // Prefer actual phase and dose; retain meal-state text when it fits as a third field.
            var p = phase == null ? "" : phase;
            var d = dose == null ? "" : dose;
            if (p.equals("") && meal != null) { p = meal; }
            if (d.equals("") && meal != null && !p.equals(meal)) { d = meal; }
            label(dc,122,147,p,15,10,184,boostColor(p),true,Graphics.FONT_SMALL);
            label(dc,130,164,d,14,10,204,doseColor(d,tone),true,Graphics.FONT_SMALL);
        }
        separator(dc,175,true);

        var iob = BoostData.iob(); var tbr = BoostData.tbr(); var isf = BoostData.isf();
        var loopAge = BoostData.loopAgeMin();
        var insulinStale = loopAge < 0 || loopAge > 20;
        label(dc,61,185,"IOB",14,10,60,TITANIUM,true,Graphics.FONT_TINY);
        label(dc,130,185,"TBR",14,10,65,TITANIUM,true,Graphics.FONT_TINY);
        label(dc,199,185,"ISF",14,10,51,TITANIUM,true,Graphics.FONT_TINY);
        label(dc,61,202,value(iob,"%.2f"," U"),18,11,65,insulinStale ? TITANIUM : iobColor(iob),true,Graphics.FONT_SMALL);
        label(dc,130,202,value(tbr,"%.2f"," U/h"),18,11,70,insulinStale ? TITANIUM : tbrColor(tbr),true,Graphics.FONT_SMALL);
        label(dc,199,202,value(isf,BoostData.isMmol() ? "%.1f" : "%d",""),18,11,48,insulinStale ? TITANIUM : CREAM,true,Graphics.FONT_SMALL);

        dc.setColor(GOLD, Graphics.COLOR_TRANSPARENT);
        dc.drawLine(95,182,95,209);
        dc.drawLine(165,182,165,209);
        dc.drawLine(36,214,224,214);
        drawVitals(dc);
    }

    function onEnterSleep() as Void { WatchUi.requestUpdate(); }
    function onExitSleep() as Void { WatchUi.requestUpdate(); }
}
