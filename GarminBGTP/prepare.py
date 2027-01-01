"""Apply the user's BGTP face and Boost message decoder to the pinned public base."""
from PIL import Image
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

root = Path(sys.argv[1])
overlay = Path(__file__).parent
ns = {"iq": "http://www.garmin.com/xml/connectiq"}
ET.register_namespace("iq", ns["iq"])
manifest = root / "manifest.xml"
tree = ET.parse(manifest)
app = tree.getroot().find("iq:application", ns)
assert app is not None
assert app.attrib["id"] == "c87388c1f2c74b3baec0ed1d11af74de"
# Private BGTP beta has its own identity, accepted by the paired BGTP Trio app.
app.attrib["id"] = "1345ae6f54834607a16ea6176f40a0a9"
app.attrib["version"] = "3.1.8"
# Only the requested device. Keep the new BGTP UUID stable.
products = app.find("iq:products", ns)
assert products is not None
for product in list(products):
    if product.attrib["id"] != "fenix7":
        products.remove(product)
assert len(products) == 1
tree.write(manifest, encoding="utf-8", xml_declaration=True)

def replace_once(path, needle, replacement):
    s = path.read_text()
    assert s.count(needle) == 1, f"upstream changed: {path.name}"
    path.write_text(s.replace(needle, replacement))

# First party face UI (no upstream view code copied into the overlay).
(root / "source/BoostFaceView.mc").write_text((overlay / "BoostFaceView.mc").read_text())

# Use the actual Trio BGTP app icon, pre-rendered to the native Fenix 7 palette.
drawables = root / "resources/drawables"
(drawables / "bgtp_emblem.png").write_bytes((overlay / "BgtpEmblem.png").read_bytes())
# Reuse the same image, swapping only warm metal pixels for native MIP shades.
emblem = Image.open(overlay / "BgtpEmblem.png").convert("RGBA")
entries = ['    <bitmap id="BgtpEmblem" filename="bgtp_emblem.png"/>']
for name, tint in (("Platinum", (1.0, 1.0, 1.0)), ("Ice", (0.89, 1.055, 1.15)),
                   ("Champagne", (1.07, 1.04, 0.97))):
    image = emblem.copy()
    pixels = []
    for r, g, b, a in emblem.getdata():
        if r >= g >= b and r - b > 25:
            v = 0.30 * r + 0.59 * g + 0.11 * b
            r, g, b = [min(255, max(0, round(v * t / 85) * 85)) for t in tint]
        pixels.append((r, g, b, a))
    image.putdata(pixels)
    filename = "bgtp_emblem_" + name.lower() + ".png"
    image.save(drawables / filename)
    entries.append(f'    <bitmap id="BgtpEmblem{name}" filename="{filename}"/>')
replace_once(drawables / "drawables.xml", "</drawables>", "\n".join(entries) + "\n</drawables>")

# Extend the existing phone-push decoding; keep ActivityMonitor and Communications
# transport exactly as upstream. All values come from the actual Trio payload.
service = root / "source/BgService.mc"
replace_once(service, '                "units"  => units,\n',
    '                "units"  => units,\n' +
    ''.join(f'                "{k}" => numOrNull(s, "{k}"),\n'
            for k in ("boostPhase", "boostDose", "boostMealState", "boostDoseTone", "boostDate", "therapyISF")))

data = root / "source/BoostData.mc"
replace_once(data, '            Application.Storage.setValue(K_UNITS, data["units"]);\n',
    '            Application.Storage.setValue(K_UNITS, data["units"]);\n' +
    ''.join(f'            Application.Storage.setValue("{k}", data.hasKey("{k}") ? data["{k}"] : null);\n'
            for k in ("boostPhase", "boostDose", "boostMealState", "boostDoseTone", "boostDate", "therapyISF")))

strings = root / "resources/strings/strings.xml"
s = strings.read_text()
s, n = re.subn(r'(<string\s+id="AppName">)[^<]*(</string>)', r'\g<1>BGTP Trio Boost\2', s)
assert n == 1
strings.write_text(s)
print("Prepared fenix7 face; assigned BGTP private beta UUID; preserved HR/steps transmitter.")

# Theme selector replaces the old foreground-only setting.
properties = root / "resources/properties.xml"
s = properties.read_text()
assert "</properties>" in s
properties.write_text(s.replace("</properties>", '    <property id="bgtpTheme" type="number">0</property>\n    <property id="bgtpLowPower" type="boolean">true</property>\n</properties>'))
settings = root / "resources/settings/settings.xml"
settings.write_text("""<settings>
    <setting propertyKey="@Properties.bgtpTheme" title="@Strings.BgtpTheme">
        <settingConfig type="list">
            <listEntry value="0">@Strings.BgtpGold</listEntry>
            <listEntry value="1">@Strings.BgtpPlatinum</listEntry>
            <listEntry value="2">@Strings.BgtpIce</listEntry>
            <listEntry value="3">@Strings.BgtpChampagne</listEntry>
        </settingConfig>
    </setting>
    <setting propertyKey="@Properties.bgtpLowPower" title="@Strings.BgtpLowPower">
        <settingConfig type="boolean"/>
    </setting>
</settings>
""")
s = strings.read_text()
strings.write_text(s.replace("</strings>", """    <string id="BgtpLowPower">Low Power Watch Face</string>
    <string id="BgtpTheme">Metal finish</string>
    <string id="BgtpGold">Black Gold Titanium Precision</string>
    <string id="BgtpPlatinum">Platinum / Graphite</string>
    <string id="BgtpIce">Titanium / Ice</string>
    <string id="BgtpChampagne">Silver / Champagne</string>
</strings>"""))
