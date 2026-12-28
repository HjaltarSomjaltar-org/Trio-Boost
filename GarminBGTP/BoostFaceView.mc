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
    var CREAM = 0xFFFFFF; // high-contrast neutral foreground, native MIP white
    const TITANIUM = 0xAAAAAA; // muted / stale data
    const RULE = 0x555555;
    const GREEN = 0x55FF55;
    const AMBER = 0xFFAA00;
    const RED = 0xFF5555;
    const BLACK = 0x000000;
    const HEART_CORAL = 0xFF5555;
    const STEPS_MINT = 0x55FFAA;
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

    // Test the whole measured text box against the circular active display,
    // not just its horizontal width. A 3px inset protects the edge on-device.
    function fitsLabel(dc, x, y, msg, f, maxWidth) as Boolean {
        var dims = dc.getTextDimensions(msg, f);
        var cx = dc.getWidth() / 2.0;
        var cy = dc.getHeight() / 2.0;
        var r = (cx < cy ? cx : cy) - 3.0;
        var dx = (x > cx ? x - cx : cx - x) + dims[0] / 2.0 + 1.0;
        var dy = (y > cy ? y - cy : cy - y) + dims[1] / 2.0 + 1.0;
        return dims[0] <= maxWidth && dx * dx + dy * dy <= r * r;
    }

    function label(dc, x, y, msg, px, minPx, maxWidth, col, bold, fallback) as Void {
        var f = fontAt(px, bold, fallback);
        var size = px;
        while (!fitsLabel(dc, x, y, msg, f, maxWidth) && size > minPx) {
            size -= 1;
            f = fontAt(size, bold, fallback);
        }
        // Never clip a safety/Boost message into a misleading partial statement.
        if (!fitsLabel(dc, x, y, msg, f, maxWidth)) {
            f = Graphics.FONT_XTINY;
        }
        if (!fitsLabel(dc, x, y, msg, f, maxWidth)) {
            msg = "See Trio";
        }
        if (!fitsLabel(dc, x, y, msg, f, maxWidth)) {
            msg = "--";
        }
        dc.setColor(col, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, f, msg, VC);
    }

    function ring(dc, x, y, r, color) as Void {
        // Filled outer/inner circles guarantee a consistent thick hollow 5 px stroke.
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x, y, r);
        dc.setColor(BLACK, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x, y, r - 5);
    }

    // Minimal hairlines, intentionally free of decorative screws and bezels.
    function divider(dc, x1, x2, y) as Void {
        dc.setPenWidth(1);
        dc.setColor(RULE, Graphics.COLOR_TRANSPARENT);
        dc.drawLine(x1, y, x2, y);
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
        return ramp(v, [[40,255,65,56],
            [54,255,85,48],
            [70,255,145,35],
            [80,225,205,35],
            [90,155,238,45],
            [100,0,255,0],
            [120,44,235,100],
            [140,28,220,160],
            [160,28,203,212],
            [180,40,175,250],
            [220,66,130,255],
            [260,88,102,246],
            [300,125,110,255],
            [350,120,96,240],
            [400,112,80,232]], false);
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
        if (phase.equals("No meal seen") || phase.equals("Observing")) { return CREAM; }
        return AMBER;
    }
    function doseColor(dose, tone) as Number {
        if (tone != null && tone.equals("limited")) { return AMBER; }
        if (tone != null && tone.equals("raised")) { return 0x55AAFF; }
        if (dose != null && dose.equals("No extra bolus")) { return CREAM; }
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

        var hrColor = hr == null || hr <= 0 ? TITANIUM : HEART_CORAL;
        var stepsColor = steps == null ? TITANIUM : STEPS_MINT;

        // Two larger activity readings, with the battery on its own centered line.
        dc.setColor(hrColor, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(51, 222, 3); dc.fillCircle(57, 222, 3);
        dc.fillPolygon([[48,223],[60,223],[54,231]]);
        label(dc,88,225,value(hr,"%d",""),24,13,49,hrColor,true,Graphics.FONT_TINY);

        dc.setColor(stepsColor, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(139,222,2); dc.fillRoundedRectangle(137,225,4,7,2);
        dc.fillCircle(147,219,2); dc.fillRoundedRectangle(145,222,4,7,2);
        label(dc,178,225,ss,24,13,54,stepsColor,true,Graphics.FONT_TINY);

        var batteryColor = stats.battery == null ? TITANIUM : (stats.battery <= 15 ? RED : (stats.battery <= 30 ? AMBER : CREAM));
        dc.setColor(batteryColor, Graphics.COLOR_TRANSPARENT);
        dc.drawRectangle(102,238,15,8); dc.fillRectangle(118,240,2,4);
        if (stats.battery != null) {
            var fill = (11 * stats.battery / 100.0).toNumber();
            if (fill > 0) { dc.fillRectangle(104,240,fill,4); }
        }
        label(dc,143,243,value(stats.battery,"%d","%"),17,10,42,batteryColor,true,Graphics.FONT_TINY);
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        var selected = Application.Properties.getValue("bgtpFontColor");
        // Upgrade the old default champagne to white; explicitly selected alternatives remain available.
        CREAM = (selected == null || selected == 0xFFFFAA) ? 0xFFFFFF : selected;
        dc.setColor(CREAM, BLACK); dc.clear();
        // Keep the entire face visible at rest on MIP; no AMOLED-style AOD layout.
        var clock = System.getClockTime();
        label(dc,130,16,dateString(),16,11,118,CREAM,true,Graphics.FONT_SMALL);
        label(dc,130,45,clock.hour.format("%02d")+":"+clock.min.format("%02d"),59,35,176,CREAM,true,Graphics.FONT_NUMBER_MEDIUM);
        divider(dc,29,231,76);

        var age = BoostData.ageMin();
        var stale = age < 0 || age > 15;
        var bg = BoostData.bg();
        var glucoseCol = stale ? TITANIUM : bgColor(bg);

        // Central BG hero, delta on the left, trend immediately alongside the value,
        // loop status and reading age on the right. All data sources are unchanged.
        label(dc,37,105,BoostData.deltaText(),27,14,45,glucoseCol,true,Graphics.FONT_SMALL);
        label(dc,118,107,BoostData.bgText(),72,38,113,glucoseCol,true,Graphics.FONT_NUMBER_HOT);
        arrow(dc,185,108,stale ? null : BoostData.dir(),glucoseCol);
        label(dc,39,129,BoostData.isMmol() ? "mmol/L" : "mg/dL",12,10,53,CREAM,false,Graphics.FONT_TINY);
        ring(dc,224,104,17,loopColor());
        label(dc,224,132,age < 0 ? "--" : (age == 0 ? "<1m" : age.format("%d")+"m"),15,10,50,stale ? TITANIUM : CREAM,true,Graphics.FONT_SMALL);

        var phase = Application.Storage.getValue("boostPhase");
        var dose = Application.Storage.getValue("boostDose");
        var meal = Application.Storage.getValue("boostMealState");
        var tone = Application.Storage.getValue("boostDoseTone");
        var boostDate = Application.Storage.getValue("boostDate");
        var nowMs = Time.now().value().toLong() * 1000;
        var boostStale = boostDate == null || boostDate > nowMs || (nowMs - boostDate) > 900000;
        if (boostStale) {
            label(dc,130,148,"Boost data unavailable",19,12,218,TITANIUM,true,Graphics.FONT_SMALL);
            label(dc,130,166,"See Trio",18,11,214,TITANIUM,false,Graphics.FONT_TINY);
        } else {
            // Prefer actual phase and dose; retain meal-state text when it fits as a third field.
            var p = phase == null ? "" : phase;
            var d = dose == null ? "" : dose;
            if (p.equals("") && meal != null) { p = meal; }
            if (d.equals("") && meal != null && !p.equals(meal)) { d = meal; }
            label(dc,130,148,p,21,13,218,boostColor(p),true,Graphics.FONT_SMALL);
            label(dc,130,166,d,19,12,214,doseColor(d,tone),true,Graphics.FONT_SMALL);
        }
        divider(dc,23,237,178);

        var iob = BoostData.iob(); var tbr = BoostData.tbr(); var isf = BoostData.isf();
        var loopAge = BoostData.loopAgeMin();
        var insulinStale = loopAge < 0 || loopAge > 20;
        label(dc,57,187,"IOB (U)",14,10,66,CREAM,true,Graphics.FONT_TINY);
        label(dc,130,187,"TBR (U/h)",14,10,70,CREAM,true,Graphics.FONT_TINY);
        label(dc,203,187,"ISF",14,10,60,CREAM,true,Graphics.FONT_TINY);
        label(dc,57,203,value(iob,"%.2f",""),28,13,66,insulinStale ? TITANIUM : iobColor(iob),true,Graphics.FONT_SMALL);
        label(dc,130,203,value(tbr,"%.2f",""),28,13,70,insulinStale ? TITANIUM : tbrColor(tbr),true,Graphics.FONT_SMALL);
        label(dc,203,203,value(isf,BoostData.isMmol() ? "%.1f" : "%d",""),28,13,60,insulinStale ? TITANIUM : CREAM,true,Graphics.FONT_SMALL);

        divider(dc,43,217,215);
        drawVitals(dc);
    }

    function onEnterSleep() as Void { WatchUi.requestUpdate(); }
    function onExitSleep() as Void { WatchUi.requestUpdate(); }
}
