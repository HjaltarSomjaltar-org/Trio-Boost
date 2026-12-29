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
    var CREAM = 0xFFFFAA; // native MIP champagne; configurable neutral text
    const TITANIUM = 0xAAAAAA; // muted / stale data
    const GOLD = 0xFFAA55; // native MIP warm metal trim
    const GREEN = 0x55FF55;
    const AMBER = 0xFFAA00;
    const RED = 0xFF5555;
    const BLACK = 0x000000;
    const HEART_CORAL = 0xFF5555;
    const STEPS_BLUE = 0x55AAFF;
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

    // Octagonal instrument pods: clipped corners, drawn with native MIP pixels.
    function pod(dc, x, y, w, h, cut) as Void {
        dc.setPenWidth(1);
        dc.setColor(GOLD, Graphics.COLOR_TRANSPARENT);
        dc.drawLine(x+cut,y,x+w-cut,y);
        dc.drawLine(x+w-cut,y,x+w,y+cut);
        dc.drawLine(x+w,y+cut,x+w,y+h-cut);
        dc.drawLine(x+w,y+h-cut,x+w-cut,y+h);
        dc.drawLine(x+w-cut,y+h,x+cut,y+h);
        dc.drawLine(x+cut,y+h,x,y+h-cut);
        dc.drawLine(x,y+h-cut,x,y+cut);
        dc.drawLine(x,y+cut,x+cut,y);
    }

    // Also bound the height of each text box so scaled fonts never cross a pod
    // boundary, including long locale strings and the numeric-font fallback.
    function boxFits(dc, x, y, msg, f, maxWidth, maxHeight) as Boolean {
        var dims = dc.getTextDimensions(msg, f);
        return dims[1] <= maxHeight && fitsLabel(dc,x,y,msg,f,maxWidth);
    }

    function boxLabel(dc,x,y,msg,px,minPx,maxWidth,maxHeight,col,bold,fallback,isMessage) as Void {
        var size = px;
        var f = fontAt(size,bold,fallback);
        while (!boxFits(dc,x,y,msg,f,maxWidth,maxHeight) && size > minPx) {
            size -= 1;
            f = fontAt(size,bold,fallback);
        }
        // Fenix 7 can fall back to bitmap fonts; try useful intermediate sizes
        // before the tiny font instead of shrinking the entire cockpit.
        if (!boxFits(dc,x,y,msg,f,maxWidth,maxHeight) &&
            (fallback == Graphics.FONT_NUMBER_HOT || fallback == Graphics.FONT_NUMBER_MEDIUM)) {
            f = Graphics.FONT_NUMBER_MEDIUM;
        }
        if (!boxFits(dc,x,y,msg,f,maxWidth,maxHeight)) { f = Graphics.FONT_SMALL; }
        if (!boxFits(dc,x,y,msg,f,maxWidth,maxHeight)) { f = Graphics.FONT_TINY; }
        if (!boxFits(dc,x,y,msg,f,maxWidth,maxHeight)) { f = Graphics.FONT_XTINY; }
        if (!boxFits(dc,x,y,msg,f,maxWidth,maxHeight)) {
            msg = isMessage ? "See Trio" : "--";
        }
        if (boxFits(dc,x,y,msg,f,maxWidth,maxHeight)) {
            dc.setColor(col,Graphics.COLOR_TRANSPARENT);
            dc.drawText(x,y,f,msg,VC);
        }
    }

    function ageText(age) as String {
        return age < 0 ? "--" : (age == 0 ? "<1m" : age.format("%d")+"m");
    }

    function isfColor(v) as Number {
        if (v == null) { return TITANIUM; }
        // The Trio watch payload carries ISF in mg/dL per unit, regardless of
        // the display preference. Same anchors as BGTP Home: 40/100/160.
        var raw = v.toFloat();
        return bgColor(raw <= 100 ? raw : 100 + (raw-100)*5);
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
    function drawVitals(dc, clockText) as Void {
        var stats = System.getSystemStats();
        var ai = Activity.getActivityInfo();
        var hr = (ai != null) ? ai.currentHeartRate : null;
        var info = ActivityMonitor.getInfo();
        var steps = (info != null) ? info.steps : null;
        var ss = steps == null ? "--" : (steps >= 10000 ? (steps / 1000.0).format("%.1f") + "k" : steps.format("%d"));
        var hrColor = hr == null || hr <= 0 ? TITANIUM : HEART_CORAL;
        var stepsColor = steps == null ? TITANIUM : STEPS_BLUE;

        // Separate activity pods flank the clock, as in the approved cockpit.
        pod(dc,19,144,55,43,9);
        pod(dc,186,144,55,43,9);
        dc.setColor(hrColor, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(43,153,4); dc.fillCircle(49,153,4);
        dc.fillPolygon([[39,154],[53,154],[46,163]]);
        boxLabel(dc,46,174,value(hr,"%d",""),23,13,44,21,hrColor,true,Graphics.FONT_TINY,false);

        dc.setColor(stepsColor, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(209,152,2); dc.fillRoundedRectangle(207,155,4,7,2);
        dc.fillCircle(217,149,2); dc.fillRoundedRectangle(215,152,4,7,2);
        boxLabel(dc,213,174,ss,22,12,44,21,stepsColor,true,Graphics.FONT_TINY,false);

        // Angular clock shoulders, independent of the two side pods.
        dc.setColor(GOLD,Graphics.COLOR_TRANSPARENT);
        dc.drawLine(78,154,88,144); dc.drawLine(88,144,172,144); dc.drawLine(172,144,182,154);
        boxLabel(dc,130,166,clockText,43,27,105,38,CREAM,true,Graphics.FONT_NUMBER_MEDIUM,false);

        // Date/battery strip, with live battery thresholds preserved.
        pod(dc,60,190,140,21,9);
        var date = Gregorian.info(Time.now(), Time.FORMAT_MEDIUM);
        var shortDate = (date.day.format("%d")+" "+date.month).toUpper();
        boxLabel(dc,99,200,shortDate,14,10,63,16,CREAM,true,Graphics.FONT_TINY,false);
        dc.setColor(GOLD,Graphics.COLOR_TRANSPARENT);
        dc.drawLine(132,193,132,207);
        var batteryColor = stats.battery == null ? TITANIUM : (stats.battery <= 15 ? RED : (stats.battery <= 30 ? AMBER : CREAM));
        dc.setColor(batteryColor, Graphics.COLOR_TRANSPARENT);
        dc.drawRectangle(138,196,14,8); dc.fillRectangle(153,198,2,4);
        if (stats.battery != null) {
            var fill = (10 * stats.battery / 100.0).toNumber();
            if (fill > 0) { dc.fillRectangle(140,198,fill,4); }
        }
        boxLabel(dc,173,200,value(stats.battery,"%d","%"),15,10,36,16,batteryColor,true,Graphics.FONT_TINY,false);
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        var selected = Application.Properties.getValue("bgtpCockpitFontColor");
        CREAM = selected == null ? 0xFFFFAA : selected;
        dc.setColor(CREAM, BLACK); dc.clear();

        // TOP: three independent octagonal therapy pods; midpoint raised.
        var iob = BoostData.iob(); var tbr = BoostData.tbr(); var isf = BoostData.isf();
        var loopAge = BoostData.loopAgeMin();
        var insulinStale = loopAge < 0 || loopAge > 20;

        pod(dc,34,41,57,44,8);
        pod(dc,100,13,60,51,9);
        pod(dc,169,41,57,44,8);
        boxLabel(dc,62,50,"IOB (U)",12,9,47,15,CREAM,true,Graphics.FONT_TINY,false);
        boxLabel(dc,62,69,value(iob,"%.2f",""),23,13,49,22,insulinStale ? TITANIUM : iobColor(iob),true,Graphics.FONT_SMALL,false);
        boxLabel(dc,130,23,"TBR",13,9,48,15,CREAM,true,Graphics.FONT_TINY,false);
        boxLabel(dc,130,40,value(tbr,"%.2f",""),23,13,51,19,insulinStale ? TITANIUM : tbrColor(tbr),true,Graphics.FONT_SMALL,false);
        boxLabel(dc,130,56,"U/h",11,9,45,11,CREAM,false,Graphics.FONT_XTINY,false);
        boxLabel(dc,198,50,"ISF",13,9,47,15,CREAM,true,Graphics.FONT_TINY,false);
        boxLabel(dc,198,69,value(isf,BoostData.isMmol() ? "%.1f" : "%d",""),24,13,49,22,insulinStale ? TITANIUM : isfColor(isf),true,Graphics.FONT_SMALL,false);

        // Gold perimeter shoulders, not a TIR gauge or a physiological signal.
        dc.setColor(GOLD,Graphics.COLOR_TRANSPARENT);
        dc.drawLine(29,88,22,108); dc.drawLine(22,108,19,138);
        dc.drawLine(231,88,238,108); dc.drawLine(238,108,241,138);
        dc.drawLine(29,191,38,205); dc.drawLine(38,205,47,213);
        dc.drawLine(231,191,222,205); dc.drawLine(222,205,213,213);

        // CENTER: BG is the main instrument; trend/delta share its dynamic
        // hue. CGM age remains distinct from the enclosed enacted-loop age.
        var age = BoostData.ageMin();
        var stale = age < 0 || age > 15;
        var bg = BoostData.bg();
        var glucoseCol = stale ? TITANIUM : bgColor(bg);
        boxLabel(dc,102,108,BoostData.bgText(),64,34,123,54,glucoseCol,true,Graphics.FONT_NUMBER_HOT,false);
        arrow(dc,176,101,stale ? null : BoostData.dir(),glucoseCol);
        boxLabel(dc,176,122,BoostData.deltaText(),21,11,37,22,glucoseCol,true,Graphics.FONT_SMALL,false);
        var units = BoostData.isMmol() ? "mmol/L" : "mg/dL";
        boxLabel(dc,112,136,units+"  CGM "+ageText(age),13,10,151,15,stale ? TITANIUM : CREAM,false,Graphics.FONT_TINY,false);
        ring(dc,224,110,16,loopColor());
        boxLabel(dc,224,110,ageText(loopAge),13,9,20,14,loopColor(),true,Graphics.FONT_TINY,false);

        // LOWER: time, HR, steps, date and battery.
        var clock = System.getClockTime();
        drawVitals(dc,clock.hour.format("%02d")+":"+clock.min.format("%02d"));

        // BOTTOM: retain true Boost messages, timestamps and dose-tone logic.
        var phase = Application.Storage.getValue("boostPhase");
        var dose = Application.Storage.getValue("boostDose");
        var meal = Application.Storage.getValue("boostMealState");
        var tone = Application.Storage.getValue("boostDoseTone");
        var boostDate = Application.Storage.getValue("boostDate");
        var nowMs = Time.now().value().toLong() * 1000;
        var boostStale = boostDate == null || boostDate > nowMs || (nowMs - boostDate) > 900000;
        if (boostStale) {
            boxLabel(dc,130,221,"Boost data unavailable",16,11,168,17,TITANIUM,true,Graphics.FONT_SMALL,true);
            boxLabel(dc,130,238,"See Trio",15,10,120,16,TITANIUM,false,Graphics.FONT_TINY,true);
        } else {
            var p = phase == null ? "" : phase;
            var d = dose == null ? "" : dose;
            if (p.equals("") && meal != null) { p = meal; }
            if (d.equals("") && meal != null && !p.equals(meal)) { d = meal; }
            boxLabel(dc,130,221,p,17,10,168,17,boostColor(p),true,Graphics.FONT_SMALL,true);
            boxLabel(dc,130,238,d,16,10,120,16,doseColor(d,tone),true,Graphics.FONT_SMALL,true);
        }
    }

    function onEnterSleep() as Void { WatchUi.requestUpdate(); }
    function onExitSleep() as Void { WatchUi.requestUpdate(); }
}
