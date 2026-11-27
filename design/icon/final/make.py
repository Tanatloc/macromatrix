"""App-icoon in het Matrix-thema (26-11), dezelfde huisstijl als PulseMatrix: bijna zwart met licht van boven, een
dunne lichtrand, wit en één koraal accent. "Mx" in de ring van de Nutrient Score; de ring heeft drie delen (eiwit,
koolhydraten, vet). Het eiwitdeel bovenaan is koraal met een zachte gloed, de andere twee zijn wit (zacht en fel).
Bewust geen punt aan het einde van de ring: dat is het hartslagbeeld van PulseMatrix (variant B, gekozen 26-11).

Gebruik: python make.py <map>   (vereist fontTools; de letters worden een pad, zodat er geen lettertype nodig is)
"""
import math, pathlib, sys
from fontTools.ttLib import TTFont
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen

out = pathlib.Path(sys.argv[1])
FONT = pathlib.Path(__file__).resolve().parents[3] / 'assets/fonts/Geist-SemiBold.ttf'
INK, CORAL = '#F5F5F7', '#FF3B4F'
R, SW = 330, 48   # lijndikte even groot als in het PulseMatrix-icoon
C = 2 * math.pi * R
# Delen van de ring: (begin, lengte, kleur, dekking) als deel van de omtrek
PARTS = [(0.0, 0.30, CORAL, 1.0), (0.34, 0.30, '#fff', 0.55), (0.68, 0.28, '#fff', 0.9)]


def letters(text='Mx', size=300, spacing=-12, base=618):
    f = TTFont(FONT); gs = f.getGlyphSet(); cmap = f.getBestCmap(); k = size / f['head'].unitsPerEm
    names = [cmap[ord(c)] for c in text]
    total = sum(gs[n].width * k for n in names) + spacing * (len(names) - 1)
    x = 512 - total / 2
    pen = SVGPathPen(gs, ntos=lambda v: f'{v:.1f}')
    for n in names:
        gs[n].draw(TransformPen(pen, (k, 0, 0, -k, x, base)))
        x += gs[n].width * k + spacing
    return pen.getCommands()


def defs(square=False):
    """Achtergrond met licht van boven, de lichtrand en de koraal gloed (dezelfde verlopen als het PulseMatrix-icoon)."""
    return ('<defs>'
            '<radialGradient id="bg" cx="50%" cy="0%" r="110%"><stop offset="0" stop-color="#1b1c22"/>'
            '<stop offset=".55" stop-color="#0b0c0f"/><stop offset="1" stop-color="#050506"/></radialGradient>'
            '<linearGradient id="rim" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#fff" stop-opacity=".28"/>'
            '<stop offset=".5" stop-color="#fff" stop-opacity=".06"/><stop offset="1" stop-color="#fff" stop-opacity=".12"/></linearGradient>'
            '<filter id="blur" x="-30%" y="-30%" width="160%" height="160%"><feGaussianBlur stdDeviation="22"/></filter>'
            '</defs>')


def mark(glow=True):
    s = f'<circle cx="512" cy="512" r="{R}" fill="none" stroke="#fff" stroke-opacity=".07" stroke-width="{SW}"/>'
    s += f'<g transform="rotate(-90 512 512)" fill="none" stroke-width="{SW}" stroke-linecap="round">'
    for off, frac, col, op in PARTS:
        dash = f'stroke-dasharray="{C*frac:.1f} {C:.1f}" stroke-dashoffset="{-C*off:.1f}"'
        # Zachte gloed onder het koraal deel (niet in het thema-icoon van Android)
        if glow and col == CORAL:
            s += f'<circle cx="512" cy="512" r="{R}" stroke="{col}" stroke-opacity=".7" {dash} filter="url(#blur)"/>'
        s += f'<circle cx="512" cy="512" r="{R}" stroke="{col}" stroke-opacity="{op}" {dash}/>'
    s += '</g>'
    s += f'<path fill="{INK}" d="{letters()}"/>'
    return s


def bg(rx):
    rim = '' if rx == 0 else f'<rect x="6" y="6" width="1012" height="1012" rx="{rx-6}" fill="none" stroke="url(#rim)" stroke-width="12"/>'
    return f'{defs()}<rect width="1024" height="1024" rx="{rx}" fill="url(#bg)"/>{rim}'


svg = lambda body: f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024">{body}</svg>\n'
scaled = lambda s, glow=True: f'<g transform="translate(512 512) scale({s}) translate(-512 -512)">{mark(glow)}</g>'
(out / 'icon.svg').write_text(svg(bg(230) + mark()))
(out / 'icon-square.svg').write_text(svg(bg(0) + mark()))
(out / 'foreground.svg').write_text(svg(defs() + scaled(0.84)))   # Android adaptief: binnen de veilige cirkel
(out / 'maskable.svg').write_text(svg(bg(0) + scaled(0.8)))  # PWA maskable
(out / 'background.svg').write_text(svg(bg(0)))   # Android adaptief: bodem met licht van boven
(out / 'monochrome.svg').write_text(svg(defs() + scaled(0.84, glow=False)))   # Android thema-icoon: zonder gloed
