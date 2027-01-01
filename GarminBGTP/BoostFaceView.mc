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
    var CREAM = 0xFFFFAA; // decorative neutral foreground
    const TITANIUM = 0xAAAAAA; // approximation of BGTP #C4B89D
    var GOLD = 0xFFAA55; // warmer native MIP bronze-gold rail
    var RIM_BRONZE = 0xAA5500; // single muted native bronze hairline
    var METAL_HIGHLIGHT = 0xFFFFAA;
    var SCREW_METAL = 0xFFAA00;
    var selectedTheme = -1;
    const GREEN = 0x00FF00;
    const AMBER = 0xFFAA00;
    const RED = 0xFF5555;
    const BLACK = 0x000000;
    const HEART_CORAL = 0xFF5555;
    const STEPS_MINT = 0x00FFAA;
    const VC = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;

    var emblemBitmap = null;
    // Foreground rendering only: background service and phone events remain untouched.
    var sleeping = false;
    var lastFrame = null;
    var fontCache = {};
    var rimX = [];
    var rimY = [];

    function initialize() { WatchFace.initialize(); }
    function onLayout(dc as Graphics.Dc) as Void {
        applyPalette();
        lastFrame = null;
        fontCache = {};
        rimX = [];
        rimY = [];
        for (var i = 0; i < 12; i++) {
            rimX.add(dc.getWidth() / 2 + Math.round(123.0 * Math.cos(i * Math.PI / 6.0)).toNumber());
            rimY.add(dc.getHeight() / 2 + Math.round(123.0 * Math.sin(i * Math.PI / 6.0)).toNumber());
        }
    }
    function onShow() as Void { lastFrame = null; }

    function lowPowerEnabled() as Boolean {
        var enabled = Application.Properties.getValue("bgtpLowPower");
        return enabled == null || enabled == true;
    }

    // Only skip when every displayed value (including the freshness state)
    // is identical. Invalidate on layout, show, theme and sleep transitions.
    function sameFrame(next) as Boolean {
        if (lastFrame == null || lastFrame.size() != next.size()) { return false; }
        for (var i = 0; i < next.size(); i++) {
            var a = lastFrame[i]; var b = next[i];
            if (a == b) { continue; }
            if (a == null || b == null) { return false; }
            if (!(a instanceof String) || !(b instanceof String) || !a.equals(b)) { return false; }
        }
        return true;
    }

    // Fixed points are in native Fenix 7 pixels.
    function fontAt(px, bold, fallback) {
        if (Graphics has :getVectorFont) {
            var key = (bold ? "b" : "r") + px.format("%d");
            if (fontCache.hasKey(key)) { return fontCache[key]; }
            var faces = bold ? ["RobotoCondensedBold", "RobotoBold"] : ["RobotoCondensedRegular", "RobotoRegular"];
            var f = Graphics.getVectorFont({:face => faces, :size => px});
            if (f != null) {
                // Keep a bounded cache; no full-screen framebuffer allocation on MIP.
                if (fontCache.size() >= 24) { fontCache = {}; }
                fontCache[key] = f;
                return f;
            }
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
        // Keep measured text off adjacent rails and rows even when the device
        // selects a different vector font or a long value.
        var maxHeight = 260;
        if (y == 17) { maxHeight = 10; }
        else if (y == 42) { maxHeight = 32; }
        else if (y == 86) { maxHeight = 50; }
        else if (y == 89) { maxHeight = 50; }
        else if (y == 116) { maxHeight = 10; }
        else if (y == 129) { maxHeight = 16; }
        else if (y == 145) { maxHeight = 16; }
        else if (y == 163) { maxHeight = 10; }
        else if (y == 182) { maxHeight = 28; }
        else if (y == 209) { maxHeight = 24; }
        else if (y == 237) { maxHeight = 20; }
        return dims[0] <= maxWidth && dims[1] <= maxHeight && dx * dx + dy * dy <= r * r;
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
        // Filled outer/inner circles guarantee a consistent thick hollow 7 px stroke.
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x, y, r);
        dc.setColor(BLACK, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x, y, r - 7);
    }

    // Each rail terminates at the center of the same slotted screw rendered
    // on the rim. Draw the head over the rail, with no background gap.
    function rimScrewX(dc, i) {
        return rimX[i];
    }
    function rimScrewY(dc, i) {
        return rimY[i];
    }
    function rimFastener(dc, x, y) as Void {
        dc.setPenWidth(1);
        dc.setColor(SCREW_METAL, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x, y, 4);
        dc.setColor(RIM_BRONZE, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x, y, 3);
        dc.setColor(METAL_HIGHLIGHT, Graphics.COLOR_TRANSPARENT);
        dc.drawLine(x - 2, y - 2, x, y - 3);
        dc.drawLine(x - 3, y - 1, x - 1, y - 1);
        dc.setColor(BLACK, Graphics.COLOR_TRANSPARENT);
        dc.drawLine(x - 2, y + 2, x + 2, y - 2);
    }

    // One thin outer line and exactly twelve original, evenly spaced screws.
    function precisionRim(dc) as Void {
        var cx = dc.getWidth() / 2;
        var cy = dc.getHeight() / 2;
        dc.setPenWidth(1);
        dc.setColor(RIM_BRONZE, Graphics.COLOR_TRANSPARENT);
        dc.drawCircle(cx, cy, 123);
        for (var i = 0; i < 12; i++) {
            rimFastener(dc, rimScrewX(dc, i), rimScrewY(dc, i));
        }
    }

    function separator(dc, y, inverse) as Void {
        dc.setColor(GOLD, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);
        if (inverse) {
            // Connect to the existing nine- and three-o'clock screws.
            // The angled shoulders stay outside the Boost message area.
            var lx = rimScrewX(dc, 6); var ly = rimScrewY(dc, 6);
            var rx = rimScrewX(dc, 0); var ry = rimScrewY(dc, 0);
            dc.drawLine(lx, ly, 16, y - 7);
            dc.drawLine(16, y - 7, 29, y - 3);
            dc.drawLine(29, y - 3, 36, y);
            dc.drawLine(36, y, 224, y);
            dc.drawLine(224, y, 231, y - 3);
            dc.drawLine(231, y - 3, 244, y - 7);
            dc.drawLine(244, y - 7, rx, ry);
            dc.setPenWidth(1);
            dc.setColor(METAL_HIGHLIGHT, Graphics.COLOR_TRANSPARENT);
            dc.drawLine(37, y - 1, 223, y - 1);
            rimFastener(dc, lx, ly);
            rimFastener(dc, rx, ry);
        } else {
            // Indices 7 and 11 are the upper-left and upper-right rim screws.
            var lx = rimScrewX(dc, 7); var ly = rimScrewY(dc, 7);
            var rx = rimScrewX(dc, 11); var ry = rimScrewY(dc, 11);
            dc.drawLine(lx, ly, 34, y + 4);
            dc.drawLine(34, y + 4, 40, y);
            dc.drawLine(40, y, 220, y);
            dc.drawLine(220, y, 226, y + 4);
            dc.drawLine(226, y + 4, rx, ry);
            dc.setPenWidth(1);
            dc.setColor(METAL_HIGHLIGHT, Graphics.COLOR_TRANSPARENT);
            dc.drawLine(41, y - 1, 219, y - 1);
            rimFastener(dc, lx, ly);
            rimFastener(dc, rx, ry);
        }
    }

    // Real Trio Boost app icon, reduced from the original artwork to 30x30
    // native MIP pixels. All four bitmap corners are inside the active circle.
    function emblem(dc, x, y) as Void {
        if (emblemBitmap != null) {
            dc.drawBitmap(x - 15, y - 15, emblemBitmap);
        }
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

    // Native MIP stops, selected for contrast on reflective black. The dynamic
    // direction stays the same as Trio: red below, pure green at 100, cyan/blue above.
    function bgColor(v) as Number {
        return ramp(v, [[40,255,0,0],
            [54,255,85,0],
            [70,255,170,0],
            [80,255,255,0],
            [90,85,255,0],
            [100,0,255,0],
            [120,0,255,85],
            [140,0,255,170],
            [160,0,255,255],
            [180,0,170,255],
            [220,0,85,255],
            [260,85,85,255],
            [300,170,85,255],
            [350,170,0,255],
            [400,170,0,255]], false);
    }

    function iobColor(v) as Number {
        // Keep negative IOB visibly red; avoid low-contrast navy at high IOB.
        if (v != null && v < 0 && v > -0.1) { return 0xFF5555; }
        return ramp(v, [[-1.5,255,0,0],[-0.5,255,0,0],[-0.3,255,85,0],[-0.1,255,85,85],
            [0,85,255,255],[1,0,255,255],[2,0,170,255],[3,0,170,255],
            [4,0,85,255],[5,85,85,255],[7.3,85,85,255],[9.6,85,85,170]], true);
    }
    function tbrColor(v) as Number {
        return ramp(v, [[0,85,255,255],[1,0,170,255],[2,0,85,255],[3.5,85,85,255]], true);
    }

    // The phone sends the scheduled Therapy reference in raw mg/dL/U.
    // The existing ISF readout remains the loop's calculated value, in user units.
    // Without a valid reference, use neutral titanium rather than guessing 100.
    function isfColor(v, reference, mmol) as Number {
        if (v == null || v <= 0 || reference == null || reference <= 0) { return TITANIUM; }
        var raw = v.toFloat() * (mmol ? 18.0 : 1.0);
        var difference = raw - reference.toFloat();
        return bgColor(100 + (difference <= 0 ? difference : difference * 5));
    }

    function loopColor(age) as Number {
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
        if (phase.equals("No meal seen") || phase.equals("Observing") || phase.equals("Watching a rise")) { return CREAM; }
        return AMBER;
    }
    function doseColor(dose, tone) as Number {
        if (tone != null && tone.equals("limited")) { return AMBER; }
        if (tone != null && tone.equals("raised")) { return 0x00AAFF; }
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
    function drawBattery(dc, battery) as Void {
        var batteryColor = battery == null ? TITANIUM : (battery <= 15 ? RED : (battery <= 30 ? AMBER : CREAM));
        // Center the complete battery group in its own row, below the vitals.
        dc.setPenWidth(1);
        dc.setColor(GOLD, Graphics.COLOR_TRANSPARENT);
        dc.drawLine(rimScrewX(dc, 4), rimScrewY(dc, 4), 76, 227);
        dc.drawLine(76,227,84,224);
        dc.drawLine(84,224,176,224);
        dc.drawLine(176,224,184,227);
        dc.drawLine(184, 227, rimScrewX(dc, 2), rimScrewY(dc, 2));
        dc.setColor(METAL_HIGHLIGHT, Graphics.COLOR_TRANSPARENT);
        dc.drawLine(85,225,175,225);
        rimFastener(dc, rimScrewX(dc, 4), rimScrewY(dc, 4));
        rimFastener(dc, rimScrewX(dc, 2), rimScrewY(dc, 2));
        dc.setColor(batteryColor, Graphics.COLOR_TRANSPARENT);
        dc.drawRectangle(99,232,18,10);
        dc.fillRectangle(117,235,2,4);
        if (battery != null) {
            var fill = (13 * battery / 100.0).toNumber();
            if (fill > 0) { dc.fillRectangle(101,234,fill,6); }
        }
        label(dc,140,237,value(battery,"%d","%"),17,11,39,batteryColor,true,Graphics.FONT_TINY);
    }

    // Slanted shoe-print silhouettes, with elongated forefoot and a
    // clear oblique heel gap. No detached toe dots that resemble a head.
    function footprint(dc, x, y, mirror) as Void {
        var m = mirror ? -1 : 1;
        dc.fillPolygon([
            [x+1*m,y-10],[x+4*m,y-9],[x+5*m,y-6],
            [x+4*m,y-3],[x+2*m,y],[x,y+2],
            [x-3*m,y+1],[x-3*m,y-3],[x-2*m,y-7]
        ]);
        dc.fillPolygon([
            [x-4*m,y+3],[x-1*m,y+4],[x+1*m,y+4],
            [x,y+7],[x-2*m,y+9],[x-5*m,y+8],
            [x-6*m,y+6]
        ]);
    }

    function drawVitals(dc, hr, steps) as Void {
        var ss = steps == null ? "--" : (steps >= 10000 ? (steps / 1000.0).format("%.1f") + "k" : steps.format("%d"));

        var hrColor = hr == null || hr <= 0 ? TITANIUM : HEART_CORAL;
        var stepsColor = steps == null ? TITANIUM : STEPS_MINT;

        // Dedicated row: neither footprint touches a divider or the step count.
        dc.setPenWidth(1);
        dc.setColor(hrColor, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(50,205,6);
        dc.fillCircle(60,205,6);
        dc.fillPolygon([[44,206],[66,206],[55,220]]);
        label(dc,94,209,hr == null || hr <= 0 ? "--" : value(hr,"%d",""),27,12,50,hrColor,true,Graphics.FONT_TINY);

        dc.setColor(GOLD, Graphics.COLOR_TRANSPARENT);
        dc.drawLine(130,199,130,222);

        dc.setColor(stepsColor, Graphics.COLOR_TRANSPARENT);
        footprint(dc,144,212,true);
        footprint(dc,157,208,false);
        label(dc,190,209,ss,27,12,49,stepsColor,true,Graphics.FONT_TINY);
    }

    // The finish is presentation only. All status and data colors retain their own ramps.
    function applyPalette() as Void {
        var finish = Application.Properties.getValue("bgtpTheme");
        if (finish == null || finish < 0 || finish > 3) { finish = 0; }
        if (finish == selectedTheme) { return; }
        selectedTheme = finish;
        lastFrame = null;
        if (finish == 1) {
            CREAM = 0xFFFFFF; GOLD = 0xAAAAAA; RIM_BRONZE = 0x555555;
            METAL_HIGHLIGHT = 0xFFFFFF; SCREW_METAL = 0xAAAAAA;
            emblemBitmap = WatchUi.loadResource(Rez.Drawables.BgtpEmblemPlatinum);
        } else if (finish == 2) {
            CREAM = 0xAAFFFF; GOLD = 0xAAAAAA; RIM_BRONZE = 0x555555;
            METAL_HIGHLIGHT = 0xAAFFFF; SCREW_METAL = 0x55AAAA;
            emblemBitmap = WatchUi.loadResource(Rez.Drawables.BgtpEmblemIce);
        } else if (finish == 3) {
            CREAM = 0xFFFFAA; GOLD = 0xAAAAAA; RIM_BRONZE = 0x555555;
            METAL_HIGHLIGHT = 0xFFFFFF; SCREW_METAL = 0xFFAA55;
            emblemBitmap = WatchUi.loadResource(Rez.Drawables.BgtpEmblemChampagne);
        } else {
            CREAM = 0xFFFFAA; GOLD = 0xFFAA55; RIM_BRONZE = 0xAA5500;
            METAL_HIGHLIGHT = 0xFFFFAA; SCREW_METAL = 0xFFAA00;
            emblemBitmap = WatchUi.loadResource(Rez.Drawables.BgtpEmblem);
        }
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        applyPalette();
        var compact = sleeping && lowPowerEnabled();
        var clock = System.getClockTime();
        var day = dateString();
        var clockText = clock.hour.format("%02d")+":"+clock.min.format("%02d");
        var age = BoostData.ageMin();
        var stale = age < 0 || age > 15;
        var bg = BoostData.bg();
        var bgText = BoostData.bgText();
        var direction = BoostData.dir();
        var delta = BoostData.deltaText();
        var mmol = BoostData.isMmol();
        var loopAge = BoostData.loopAgeMin();
        var battery = System.getSystemStats().battery;
        var ageText = age < 0 ? "--" : (age == 0 ? "<1m" : age.format("%d")+"m");
        var units = mmol ? "mmol/L" : "mg/dL";
        var phase = Application.Storage.getValue("boostPhase");
        var dose = Application.Storage.getValue("boostDose");
        var meal = Application.Storage.getValue("boostMealState");
        var tone = Application.Storage.getValue("boostDoseTone");
        var boostDate = Application.Storage.getValue("boostDate");
        var nowMs = Time.now().value().toLong() * 1000;
        var boostStale = boostDate == null || boostDate > nowMs || (nowMs - boostDate) > 900000;

        var signature = [compact, selectedTheme, day, clockText, age, bg, bgText,
            direction, delta, mmol, loopAge, battery, boostStale];
        var iob = null; var tbr = null; var isf = null; var reference = null;
        var hr = null; var steps = null;
        if (!compact) {
            iob = BoostData.iob(); tbr = BoostData.tbr(); isf = BoostData.isf();
            reference = Application.Storage.getValue("therapyISF");
            var ai = Activity.getActivityInfo();
            hr = ai != null ? ai.currentHeartRate : null;
            var info = ActivityMonitor.getInfo();
            steps = info != null ? info.steps : null;
            signature.addAll([phase, dose, meal, tone, iob, tbr, isf, reference, hr, steps]);
        }
        if (sameFrame(signature)) { return; }
        var glucoseCol = stale ? TITANIUM : bgColor(bg);
        dc.setColor(CREAM, BLACK); dc.clear();
        if (compact) {
            // MIP remains readable: keep actual glucose, age, direction, loop
            // freshness and battery; never suggest current data if it is stale.
            dc.setColor(RIM_BRONZE, Graphics.COLOR_TRANSPARENT);
            dc.setPenWidth(1);
            dc.drawCircle(130,130,123);
            label(dc,130,24,day,13,10,104,CREAM,true,Graphics.FONT_SMALL);
            label(dc,130,57,clockText,43,29,140,CREAM,true,Graphics.FONT_NUMBER_MEDIUM);
            dc.setColor(GOLD, Graphics.COLOR_TRANSPARENT);
            dc.drawLine(48,79,212,79);
            label(dc,98,114,bgText,61,36,130,glucoseCol,true,Graphics.FONT_NUMBER_HOT);
            arrow(dc,194,103,stale ? null : direction,glucoseCol);
            label(dc,194,128,delta,21,13,45,glucoseCol,true,Graphics.FONT_SMALL);
            label(dc,130,151,units+" · "+ageText,16,10,158,stale ? TITANIUM : CREAM,true,Graphics.FONT_SMALL);
            dc.setColor(GOLD, Graphics.COLOR_TRANSPARENT);
            dc.drawLine(48,168,212,168);
            ring(dc,70,187,11,loopColor(loopAge));
            label(dc,142,187,(stale || boostStale) ? "See Trio" : "Loop",16,11,105,(stale || boostStale) ? TITANIUM : CREAM,true,Graphics.FONT_SMALL);
            // Compact battery: no lower decorative rails or extra screws.
            var batteryColor = battery == null ? TITANIUM : (battery <= 15 ? RED : (battery <= 30 ? AMBER : CREAM));
            dc.setColor(batteryColor, Graphics.COLOR_TRANSPARENT);
            dc.drawRectangle(96,218,18,10);
            dc.fillRectangle(114,221,2,4);
            if (battery != null) {
                var fill = (13 * battery / 100.0).toNumber();
                if (fill > 0) { dc.fillRectangle(98,220,fill,6); }
            }
            label(dc,144,223,value(battery,"%d","%"),18,11,53,batteryColor,true,Graphics.FONT_SMALL);
            lastFrame = signature;
            return;
        }

        precisionRim(dc);
        label(dc,130,17,day,13,10,104,CREAM,true,Graphics.FONT_SMALL);
        emblem(dc,72,43);
        label(dc,145,42,clockText,43,29,110,CREAM,true,Graphics.FONT_NUMBER_MEDIUM);
        separator(dc,60,false);
        label(dc,82,86,bgText,61,36,114,glucoseCol,true,Graphics.FONT_NUMBER_HOT);
        arrow(dc,151,89,stale ? null : direction,glucoseCol);
        label(dc,183,89,delta,23,13,39,glucoseCol,true,Graphics.FONT_SMALL);
        label(dc,183,113,ageText,14,10,39,stale ? TITANIUM : CREAM,true,Graphics.FONT_SMALL);
        label(dc,82,116,units,12,10,78,CREAM,false,Graphics.FONT_TINY);
        ring(dc,225,98,16,loopColor(loopAge));
        if (boostStale) {
            label(dc,130,129,"Boost data unavailable",20,11,224,TITANIUM,true,Graphics.FONT_SMALL);
            label(dc,130,145,"See Trio",19,11,202,TITANIUM,true,Graphics.FONT_TINY);
        } else {
            // Prefer actual phase and dose; retain meal-state text when it fits as a third field.
            var p = phase == null ? "" : phase;
            var d = dose == null ? "" : dose;
            if (p.equals("") && meal != null) { p = meal; }
            if (d.equals("") && meal != null && !p.equals(meal)) { d = meal; }
            label(dc,130,129,p,20,11,224,boostColor(p),true,Graphics.FONT_SMALL);
            label(dc,130,145,d,20,11,202,doseColor(d,tone),true,Graphics.FONT_SMALL);
        }
        separator(dc,155,true);

        var insulinStale = loopAge < 0 || loopAge > 20;
        label(dc,62,163,"IOB (U)",11,10,61,CREAM,true,Graphics.FONT_TINY);
        label(dc,130,163,"TBR (U/h)",11,10,61,CREAM,true,Graphics.FONT_TINY);
        label(dc,198,163,"ISF",11,10,61,CREAM,true,Graphics.FONT_TINY);
        label(dc,62,182,value(iob,"%.2f",""),34,13,62,insulinStale ? TITANIUM : iobColor(iob),true,Graphics.FONT_SMALL);
        label(dc,130,182,value(tbr,"%.2f",""),34,13,64,insulinStale ? TITANIUM : tbrColor(tbr),true,Graphics.FONT_SMALL);
        label(dc,198,182,value(isf,mmol ? "%.1f" : "%d",""),34,13,62,insulinStale ? TITANIUM : isfColor(isf,reference,mmol),true,Graphics.FONT_SMALL);

        dc.setColor(GOLD, Graphics.COLOR_TRANSPARENT);
        dc.drawLine(96,159,96,196);
        dc.drawLine(164,159,164,196);
        dc.drawLine(rimScrewX(dc, 5), rimScrewY(dc, 5), 36, 198);
        dc.drawLine(36,198,224,198);
        dc.drawLine(224, 198, rimScrewX(dc, 1), rimScrewY(dc, 1));
        dc.setColor(METAL_HIGHLIGHT, Graphics.COLOR_TRANSPARENT);
        dc.drawLine(37,197,223,197);
        rimFastener(dc, rimScrewX(dc, 5), rimScrewY(dc, 5));
        rimFastener(dc, rimScrewX(dc, 1), rimScrewY(dc, 1));
        drawVitals(dc, hr, steps);
        drawBattery(dc, battery);
        lastFrame = signature;
    }

    function onEnterSleep() as Void {
        sleeping = true;
        if (lowPowerEnabled()) { lastFrame = null; WatchUi.requestUpdate(); }
    }
    function onExitSleep() as Void {
        sleeping = false;
        lastFrame = null;
        WatchUi.requestUpdate();
    }
}
