"""Apply the user's BGTP face and Boost message decoder to the pinned public base."""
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
app.attrib["version"] = "3.1.4"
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
replace_once(drawables / "drawables.xml", "</drawables>",
    '    <bitmap id="BgtpEmblem" filename="bgtp_emblem.png"/>\n</drawables>')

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

# Trio-only settings: expose neutral foreground palette, not AAPS connection options.
properties = root / "resources/properties.xml"
s = properties.read_text()
assert "</properties>" in s
properties.write_text(s.replace("</properties>", '    <property id="bgtpFontColor" type="number">16777130</property>\n</properties>'))
settings = root / "resources/settings/settings.xml"
settings.write_text("""<settings>
    <setting propertyKey="@Properties.bgtpFontColor" title="@Strings.BgtpFontColor">
        <settingConfig type="list">
            <listEntry value="16777130">@Strings.BgtpChampagne</listEntry>
            <listEntry value="16777215">@Strings.BgtpWhite</listEntry>
            <listEntry value="11184810">@Strings.BgtpSilver</listEntry>
            <listEntry value="16755285">@Strings.BgtpGold</listEntry>
            <listEntry value="11206655">@Strings.BgtpIce</listEntry>
        </settingConfig>
    </setting>
</settings>
""")
s = strings.read_text()
strings.write_text(s.replace("</strings>", """    <string id="BgtpFontColor">Font color</string>
    <string id="BgtpChampagne">Champagne</string>
    <string id="BgtpWhite">White</string>
    <string id="BgtpSilver">Silver</string>
    <string id="BgtpGold">Gold</string>
    <string id="BgtpIce">Ice blue</string>
</strings>"""))
