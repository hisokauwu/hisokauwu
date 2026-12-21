"""
Genera el plano corregido del remolque de comida (SVG) a escala real.
Uso:  python3 plano_corregido.py  ->  plano_corregido.svg
Todas las medidas están en metros; S = píxeles por metro en los dibujos.
"""
import os

S = 280.0
W, H = 1800, 2610
out = []


def add(s):
    out.append(s)


def txt(x, y, s, size=20, anchor="start", weight="normal", color="#1f2933", italic=False):
    st = ' font-style="italic"' if italic else ""
    add(f'<text x="{x:.1f}" y="{y:.1f}" font-size="{size}" text-anchor="{anchor}" '
        f'font-weight="{weight}" fill="{color}"{st}>{s}</text>')


def rect(x, y, w, h, fill="none", stroke="#1f2933", sw=2, dash=None, rx=0, opacity=1):
    d = f' stroke-dasharray="{dash}"' if dash else ""
    add(f'<rect x="{x:.1f}" y="{y:.1f}" width="{w:.1f}" height="{h:.1f}" rx="{rx}" fill="{fill}" '
        f'stroke="{stroke}" stroke-width="{sw}"{d} opacity="{opacity}"/>')


def line(x1, y1, x2, y2, stroke="#1f2933", sw=2, dash=None):
    d = f' stroke-dasharray="{dash}"' if dash else ""
    add(f'<line x1="{x1:.1f}" y1="{y1:.1f}" x2="{x2:.1f}" y2="{y2:.1f}" stroke="{stroke}" '
        f'stroke-width="{sw}"{d}/>')


def dim_h(x1, x2, y, label, ext_from=None, size=19, color="#0b5394"):
    """Horizontal dimension line with arrows and label above."""
    line(x1, y, x2, y, color, 1.6)
    add(f'<path d="M{x1},{y} l10,-5 l0,10 z M{x2},{y} l-10,-5 l0,10 z" fill="{color}"/>')
    if ext_from is not None:
        line(x1, ext_from, x1, y + 6, color, 1, "4 3")
        line(x2, ext_from, x2, y + 6, color, 1, "4 3")
    txt((x1 + x2) / 2, y - 7, label, size, "middle", "bold", color)


def dim_v(x, y1, y2, label, ext_from=None, size=19, color="#0b5394", side="left"):
    line(x, y1, x, y2, color, 1.6)
    add(f'<path d="M{x},{y1} l-5,10 l10,0 z M{x},{y2} l-5,-10 l10,0 z" fill="{color}"/>')
    if ext_from is not None:
        line(ext_from, y1, x + (6 if side == "left" else -6), y1, color, 1, "4 3")
        line(ext_from, y2, x + (6 if side == "left" else -6), y2, color, 1, "4 3")
    ym = (y1 + y2) / 2
    dx = -9 if side == "left" else 9
    add(f'<text x="{x + dx:.1f}" y="{ym:.1f}" font-size="{size}" font-weight="bold" fill="{color}" '
        f'text-anchor="middle" transform="rotate(-90 {x + dx:.1f} {ym:.1f})">{label}</text>')


def callout(x1, y1, x2, y2, label, size=17, anchor="start", color="#1f2933"):
    line(x1, y1, x2, y2, "#52606d", 1.3)
    add(f'<circle cx="{x1:.1f}" cy="{y1:.1f}" r="3.5" fill="#52606d"/>')
    for k, part in enumerate(label.split("|")):
        txt(x2 + (6 if anchor == "start" else -6), y2 + 6 + k * (size + 3), part, size, anchor,
            "normal", color)


def panel(x, y, w, h, title):
    rect(x, y, w, h, "#ffffff", "#9aa5b1", 1.5, rx=8)
    rect(x, y, w, 44, "#1f3a5f", "#1f3a5f", 1, rx=8)
    rect(x, y + 30, w, 14, "#1f3a5f", "#1f3a5f", 0)
    txt(x + 18, y + 30, title, 22, "start", "bold", "#ffffff")


# ---------------------------------------------------------------------------- medidas clave
L_BOX, W_BOX, H_BOX = 2.00, 1.25, 1.90       # caja exterior
Z_BOX = 0.35                                 # bajo de la caja sobre el suelo
T_WALL = 0.035                               # pared: tubo 25 + ACM 3 + forro 3-5 mm
T_FLOOR, T_ROOF = 0.05, 0.05
L_TONGUE = 0.80
AXLE_FROM_FRONT = 1.20                       # centro del eje desde el frente de la caja (60 %)
R_WHEEL = 0.285                              # aro 13" (~0.57 m de diámetro)
FLOOR_IN = Z_BOX + T_FLOOR                   # piso interior 0.40 sobre el suelo
H_IN = H_BOX - T_FLOOR - T_ROOF              # 1.80 interior
COUNTER_H = 0.90                             # altura de mesón sobre el piso interior
WIN_SILL = 0.95                              # alféizar sobre el piso interior
WIN_H, WIN_L = 0.75, 1.40
WIN_X0 = 0.15                                # inicio de la ventana desde el frente de la caja

IN_L = L_BOX - 2 * T_WALL                    # 1.93
IN_W = W_BOX - 2 * T_WALL                    # 1.18
D_SERV = 0.45                                # mesón de despacho (lado ventana)
D_SHELF = 0.20                               # repisa mural (pared opuesta, sobre 1.00 m)
D_COOK = 0.50                                # zona de cocción contra el frente
AISLE = IN_W - D_SERV - D_SHELF              # 0.53

RED, RED_D = "#c62828", "#8e1b1b"
STEEL = "#8a949e"

add(f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}" '
    f'font-family="DejaVu Sans, Arial, sans-serif">')
add('<defs><pattern id="grid" width="22" height="22" patternUnits="userSpaceOnUse">'
    '<path d="M22 0 L0 0 0 22" fill="none" stroke="#e3e8ee" stroke-width="1"/></pattern>'
    '<pattern id="hatch" width="10" height="10" patternUnits="userSpaceOnUse" patternTransform="rotate(45)">'
    '<line x1="0" y1="0" x2="0" y2="10" stroke="#7b8794" stroke-width="2"/></pattern>'
    '<pattern id="checker" width="12" height="12" patternUnits="userSpaceOnUse">'
    '<rect width="12" height="12" fill="#cfd5db"/><path d="M0 12 L6 6 M6 12 L12 6" stroke="#aab4be" stroke-width="2"/></pattern>'
    '</defs>')
rect(0, 0, W, H, "url(#grid)", "none", 0)
rect(0, 0, W, H, "none", "#1f2933", 3)

# ---------------------------------------------------------------------------- encabezado
rect(20, 20, W - 40, 118, "#ffffff", "#1f2933", 3)
txt(W / 2, 66, "PLANO CORREGIDO: REMOLQUE DE COMIDA RÁPIDA · 1 OPERADOR", 38, "middle", "bold")
txt(W / 2, 108, "Caja exterior 2.00 × 1.25 × 1.90 m · Interior útil 1.93 × 1.18 × 1.80 m · "
    "Largo total 2.80 m · Alto total 2.25 m · Monoeje", 23, "middle")

# ---------------------------------------------------------------------------- 1. vista lateral
px, py, pw, ph = 30, 160, 1160, 880
panel(px, py, pw, ph, "1 · VISTA LATERAL (LADO DE ATENCIÓN) · escala real")
GY = py + ph - 105                    # línea de suelo
OX = px + 190                         # punta del enganche (x = 0)


def ex(m):
    return OX + m * S


def ez(m):
    return GY - m * S


line(px + 30, GY, px + pw - 30, GY, "#52606d", 2)
add(f'<rect x="{px + 30}" y="{GY}" width="{pw - 60}" height="14" fill="url(#hatch)" opacity="0.5"/>')

bx0, bx1 = ex(L_TONGUE), ex(L_TONGUE + L_BOX)
# lanza en V (vista lateral) y caja de gas
line(ex(0.02), ez(0.40), bx0, ez(0.40), STEEL, 9)
add(f'<circle cx="{ex(0.03)}" cy="{ez(0.40)}" r="13" fill="{STEEL}" stroke="#1f2933" stroke-width="2"/>')
line(ex(0.18), ez(0.40), ex(0.18), ez(0.10), "#52606d", 6)
add(f'<circle cx="{ex(0.18)}" cy="{ez(0.06)}" r="16" fill="#3e4c59"/>')
rect(ex(0.26), ez(0.86), 0.36 * S, 0.42 * S, "#e9edf1", "#1f2933", 2)
for k in range(4):
    line(ex(0.30), ez(0.80) + k * 8, ex(0.37), ez(0.80) + k * 8, "#52606d", 2)
callout(ex(0.44), ez(0.80), ex(-0.55), ez(1.55), "Caja de gas ventilada|sobre la lanza|(cilindro 5 kg AFUERA)", 16)
callout(ex(0.03), ez(0.40), ex(-0.55), ez(0.92), "Enganche con|rótula 360°", 16)

# caja
rect(bx0, ez(Z_BOX + H_BOX), L_BOX * S, H_BOX * S, RED, RED_D, 3)
rect(bx0, ez(Z_BOX + 0.32), L_BOX * S, 0.32 * S, "url(#checker)", RED_D, 2)
# ventana
wx0 = bx0 + WIN_X0 * S
wz0 = FLOOR_IN + WIN_SILL
rect(wx0, ez(wz0 + WIN_H), WIN_L * S, WIN_H * S, "#dbe9f6", "#1f2933", 3)
line(wx0, ez(wz0 + WIN_H) - 4, wx0 + WIN_L * S, ez(wz0 + WIN_H) - 4, "#1f2933", 3)
# toldo abierto (tapa con pistones)
add(f'<path d="M{wx0 - 10},{ez(wz0 + WIN_H) - 6} L{wx0 + WIN_L * S + 10},{ez(wz0 + WIN_H) - 6} '
    f'L{wx0 + WIN_L * S - 20},{ez(wz0 + WIN_H) - 46} L{wx0 + 20},{ez(wz0 + WIN_H) - 46} z" '
    f'fill="#b71c1c" stroke="#1f2933" stroke-width="2"/>')
# repisa exterior plegable a la altura del mesón
rz = FLOOR_IN + COUNTER_H
rect(wx0, ez(rz) - 4, WIN_L * S, 10, "#c5ccd3", "#1f2933", 2)
# mesón interior (línea punteada) visto por la ventana
line(wx0, ez(rz), wx0 + WIN_L * S, ez(rz), "#52606d", 1.5, "6 4")
# rueda, eje, paso de rueda
axx = bx0 + AXLE_FROM_FRONT * S
add(f'<path d="M{axx - 0.33 * S},{ez(Z_BOX)} A{0.33 * S},{0.33 * S} 0 0 1 {axx + 0.33 * S},{ez(Z_BOX)} z" '
    f'fill="#3e4c59" stroke="#1f2933" stroke-width="2"/>')
add(f'<circle cx="{axx}" cy="{ez(R_WHEEL)}" r="{R_WHEEL * S}" fill="#2d3741" stroke="#111" stroke-width="3"/>')
add(f'<circle cx="{axx}" cy="{ez(R_WHEEL)}" r="{R_WHEEL * S * 0.55}" fill="#c5ccd3" stroke="#52606d" stroke-width="2"/>')
line(axx, ez(R_WHEEL) - R_WHEEL * S - 30, axx, GY + 20, "#0b5394", 1.2, "8 5")
# estabilizadores
for sx in (bx0 + 0.07 * S, bx1 - 0.07 * S):
    rect(sx - 9, ez(Z_BOX) - 2, 18, (Z_BOX - 0.03) * S, "#52606d", "#1f2933", 1.5)
    rect(sx - 22, GY - 10, 44, 10, "#3e4c59", "#1f2933", 1)

# cotas lateral
dim_h(ex(0), ex(L_TONGUE + L_BOX), GY + 62, "2.80 m largo total", ext_from=GY + 5)
dim_h(ex(0), bx0, GY + 34, "0.80 m lanza")
dim_h(bx0, axx, ez(0.0) + 34 - 0, "")
txt((bx0 + axx) / 2 + 60, GY + 28, "1.20 m (60 %)", 17, "middle", "bold", "#0b5394")
dim_h(bx0, bx1, ez(Z_BOX + H_BOX) - 30, "2.00 m caja", ext_from=ez(Z_BOX + H_BOX) - 5)
dim_h(wx0, wx0 + WIN_L * S, ez(wz0) - 22, "Ventana 1.40 m")
dim_v(bx1 + 40, ez(Z_BOX + H_BOX), ez(Z_BOX), "1.90 caja", ext_from=bx1 + 2, side="right")
dim_v(bx1 + 95, ez(Z_BOX + H_BOX), GY, "2.25 m total", ext_from=bx1 + 2, side="right")
dim_v(bx1 + 40, ez(Z_BOX), GY, "0.35", side="right", size=16)
dim_v(wx0 + WIN_L * S + 40, ez(wz0 + WIN_H), ez(wz0), "0.75", side="right", size=17)
dim_v(bx0 - 22, ez(wz0), ez(FLOOR_IN), "0.95 alféizar", side="left", size=15)
txt(wx0 + WIN_L * S / 2, ez(rz) + 34, "Repisa plegable exterior 0.30 m (a 0.90 m)", 15,
    "middle", "bold", "#ffffff")
txt(wx0 + WIN_L * S / 2, ez(wz0 + WIN_H) - 56, "Tapa con pistones · dintel 0.15 m", 15, "middle",
    "normal", "#52606d", True)
txt(px + 24, GY + 96, "Eje de torsión ≥ 500 kg, aro 13\" · 4 estabilizadores · piso interior a 0.40 m del suelo",
    16, "start", "normal", "#52606d", True)

# ---------------------------------------------------------------------------- 2. corte trasero
qx, qy, qw, qh = 1210, 160, 560, 880
panel(qx, qy, qw, qh, "2 · CORTE TRANSVERSAL")
CX0 = qx + 105                  # borde exterior izquierdo (lado de atención)


def cx(m):
    return CX0 + m * S


line(qx + 20, GY, qx + qw - 20, GY, "#52606d", 2)
rect(cx(0), ez(Z_BOX + H_BOX), W_BOX * S, H_BOX * S, "#f6d6d6", RED_D, 3)
rect(cx(T_WALL), ez(Z_BOX + H_BOX - T_ROOF), IN_W * S, H_IN * S, "#ffffff", "#52606d", 1.5)
# abertura de ventana en pared izquierda
rect(cx(0) - 3, ez(wz0 + WIN_H), T_WALL * S + 6, WIN_H * S, "#dbe9f6", "#1f2933", 1.5)
# mesón de despacho
rect(cx(T_WALL), ez(rz), D_SERV * S, (COUNTER_H) * S, "#e0e6eb", "#1f2933", 2)
rect(cx(T_WALL), ez(rz) - 6, D_SERV * S, 6, "#9aa5b1", "#1f2933", 1)
txt(cx(T_WALL + D_SERV / 2), ez(FLOOR_IN + 0.50), "Mesón", 16, "middle", "bold")
txt(cx(T_WALL + D_SERV / 2), ez(FLOOR_IN + 0.50) + 20, "0.45", 16, "middle")
# repisas murales en la pared opuesta
for zz in (FLOOR_IN + 1.05, FLOOR_IN + 1.45):
    rect(cx(W_BOX - T_WALL - D_SHELF), ez(zz), D_SHELF * S, 8, "#9aa5b1", "#1f2933", 1.5)
txt(cx(W_BOX - T_WALL - D_SHELF / 2), ez(FLOOR_IN + 1.05) + 26, "Repisa", 15, "middle", "bold")
txt(cx(W_BOX - T_WALL - D_SHELF / 2), ez(FLOOR_IN + 1.05) + 44, "mural 0.20", 15, "middle")
# operador
ox_ = cx(T_WALL + D_SERV + AISLE / 2)
add(f'<circle cx="{ox_}" cy="{ez(FLOOR_IN + 1.62)}" r="20" fill="#f5c58a" stroke="#1f2933" stroke-width="2"/>')
rect(ox_ - 26, ez(FLOOR_IN + 1.50), 52, 0.62 * S, "#3f6fa8", "#1f2933", 2, rx=10)
rect(ox_ - 20, ez(FLOOR_IN + 0.88), 16, 0.86 * S, "#2d3741", "none", 0)
rect(ox_ + 4, ez(FLOOR_IN + 0.88), 16, 0.86 * S, "#2d3741", "none", 0)
# ruedas bajo la caja
for side in (0.16, W_BOX - 0.16):
    rect(cx(side) - 0.08 * S, ez(2 * R_WHEEL), 0.16 * S, 2 * R_WHEEL * S, "#2d3741", "#111", 2, rx=10)
    rect(cx(side) - 0.10 * S, ez(Z_BOX + 0.25), 0.20 * S, 0.25 * S, "url(#hatch)", "#52606d", 1.5)
dim_h(cx(T_WALL), cx(T_WALL + D_SERV), ez(Z_BOX + H_BOX) - 30, "0.45", size=16)
dim_h(cx(T_WALL + D_SERV), cx(W_BOX - T_WALL - D_SHELF), ez(Z_BOX + H_BOX) - 30, "0.53", size=16)
dim_h(cx(W_BOX - T_WALL - D_SHELF), cx(W_BOX - T_WALL), ez(Z_BOX + H_BOX) - 30, "0.20", size=16)
dim_h(cx(T_WALL), cx(W_BOX - T_WALL), ez(Z_BOX + H_BOX) - 66, "1.18 interior", size=17)
dim_h(cx(0), cx(W_BOX), GY + 30, "1.25 exterior", ext_from=GY + 4, size=17)
dim_v(cx(W_BOX) + 40, ez(Z_BOX + H_BOX - T_ROOF), ez(FLOOR_IN), "1.80 interior", side="right", size=17)
dim_v(cx(0) - 40, ez(rz), ez(FLOOR_IN), "0.90", side="left", size=16)
txt(qx + qw / 2, qy + qh - 36, "Pasillo libre 0.53 m (0.73 m a nivel de piso)", 16, "middle", "bold", "#2e7d32")
txt(cx(0) - 20, ez(wz0 + WIN_H / 2) - 6, "Vent.", 14, "end", "normal", "#52606d")
txt(qx + qw / 2, qy + qh - 12, "Lado de atención ← · → pared posterior", 15, "middle", "normal", "#52606d", True)

# ---------------------------------------------------------------------------- 3. planta
rx_, ry_, rw_, rh_ = 30, 1060, 1160, 650
panel(rx_, ry_, rw_, rh_, "3 · PLANTA / DISTRIBUCIÓN INTERIOR (1 operador)")
PX0 = rx_ + 170                      # punta del enganche
PY_SERV = ry_ + rh_ - 160            # borde exterior del lado de atención (abajo)


def pxm(m):
    return PX0 + m * S


def pym(m):          # m = distancia desde el borde exterior del lado de atención
    return PY_SERV - m * S


# lanza en V + caja de gas
line(pxm(0.02), pym(W_BOX / 2), pxm(L_TONGUE), pym(0.18), STEEL, 9)
line(pxm(0.02), pym(W_BOX / 2), pxm(L_TONGUE), pym(W_BOX - 0.18), STEEL, 9)
add(f'<circle cx="{pxm(0.03)}" cy="{pym(W_BOX / 2)}" r="13" fill="{STEEL}" stroke="#1f2933" stroke-width="2"/>')
rect(pxm(0.36), pym(W_BOX / 2 + 0.19), 0.38 * S, 0.38 * S, "#e9edf1", "#1f2933", 2)
add(f'<circle cx="{pxm(0.55)}" cy="{pym(W_BOX / 2)}" r="{0.13 * S}" fill="#ffd54f" stroke="#1f2933" stroke-width="2"/>')
txt(pxm(0.55), pym(W_BOX / 2) + 6, "Gas", 15, "middle", "bold")
txt(pxm(0.55), pym(W_BOX / 2 + 0.19) - 10, "Caja ventilada", 14, "middle", "normal", "#52606d")

# caja (paredes)
bx = pxm(L_TONGUE)
rect(bx, pym(W_BOX), L_BOX * S, W_BOX * S, "#e7c3c3", RED_D, 3)
ix0, iy0 = bx + T_WALL * S, pym(W_BOX - T_WALL)


def ipx(m):          # desde la pared interior del frente
    return ix0 + m * S


def ipy(m):          # desde la pared interior del lado de atención
    return pym(T_WALL + m)


rect(ix0, iy0, IN_L * S, IN_W * S, "#ffffff", "#52606d", 1.5)
# ventana en el lado de atención
line(bx + WIN_X0 * S, PY_SERV, bx + (WIN_X0 + WIN_L) * S, PY_SERV, "#1565c0", 8)
txt(bx + (WIN_X0 + WIN_L / 2) * S, PY_SERV + 30, "Ventana de atención 1.40 × 0.75 m", 17, "middle", "bold", "#1565c0")
# pasos de rueda
axp = bx + AXLE_FROM_FRONT * S
for y0 in (0.0, IN_W - 0.20):
    rect(axp - 0.32 * S, ipy(y0 + 0.20), 0.64 * S, 0.20 * S, "url(#hatch)", "#52606d", 1.2)
line(axp, pym(W_BOX) - 25, axp, PY_SERV + 50, "#0b5394", 1.2, "8 5")
txt(axp + 6, pym(W_BOX) - 30, "Eje", 15, "start", "bold", "#0b5394")
# mesón de despacho (lado de atención)
rect(ipx(0), ipy(D_SERV), IN_L * S, D_SERV * S, "#e0e6eb", "#1f2933", 2, opacity=0.85)
# frigobar bajo el mesón
rect(ipx(0.40), ipy(0.45), 0.47 * S, 0.43 * S, "none", "#2e7d32", 2.5, "7 4")
txt(ipx(0.635), ipy(0.12), "Frigobar", 15, "middle", "bold", "#2e7d32")
txt(ipx(0.635), ipy(0.12) + 18, "(bajo mesón)", 13, "middle", "normal", "#2e7d32")
txt(ipx(1.10), ipy(0.25), "Despacho y ensamble", 17, "middle", "bold")
txt(ipx(1.10), ipy(0.25) + 20, "1.35 × 0.45 m", 15, "middle")
# lavamanos al fondo del mesón, junto a la puerta
rect(ipx(IN_L - 0.38), ipy(D_SERV), 0.38 * S, D_SERV * S, "#d7ecfb", "#1f2933", 2)
rect(ipx(IN_L - 0.34), ipy(0.37), 0.30 * S, 0.25 * S, "#ffffff", "#1565c0", 2, rx=6)
txt(ipx(IN_L - 0.19), ipy(0.05), "Lavamanos", 14, "middle", "bold", "#1565c0")
# zona de cocción contra el frente
rect(ipx(0), ipy(IN_W), D_COOK * S, (IN_W - D_SERV) * S, "#fde2c8", "#1f2933", 2)
rect(ipx(0.03), ipy(IN_W - 0.02), 0.44 * S, 0.42 * S, "#c5ccd3", "#1f2933", 1.5)
txt(ipx(0.25), ipy(IN_W - 0.20), "Plancha", 15, "middle", "bold")
rect(ipx(0.03), ipy(IN_W - 0.46), 0.44 * S, 0.25 * S, "#ffe082", "#1f2933", 1.5)
txt(ipx(0.25), ipy(IN_W - 0.60), "Freidora", 15, "middle", "bold")
rect(ipx(0) + 4, ipy(IN_W) + 4, D_COOK * S - 8, (IN_W - D_SERV) * S - 8, "none", "#e65100", 2, "10 6")
callout(ipx(0.06), ipy(IN_W - 0.06), pxm(0.02), pym(W_BOX) - 26, "Campana con extractor|sobre la cocción (0.50 m)", 16)
# repisa mural en la pared posterior
rect(ipx(D_COOK), ipy(IN_W), (IN_L - D_COOK - 0.12) * S, D_SHELF * S, "none", "#52606d", 2, "7 4")
txt(ipx(0.56), ipy(IN_W - 0.13), "Repisa mural 0.20 m (sobre 1.00 m)", 15, "start", "normal", "#52606d")
# operador y pasillo
add(f'<circle cx="{ipx(1.00)}" cy="{ipy(D_SERV + AISLE / 2)}" r="24" fill="#3f6fa8" stroke="#1f2933" stroke-width="2"/>')
txt(ipx(1.00), ipy(D_SERV + AISLE / 2) + 6, "Op.", 14, "middle", "bold", "#ffffff")
txt(ipx(1.52), ipy(D_SERV + AISLE / 2) + 6, "Pasillo 0.53 m", 17, "middle", "bold", "#2e7d32")
# puerta trasera (pared posterior del remolque) y extintor
door_y0, door_y1 = 0.48, 1.13
line(ipx(IN_L) + 5, ipy(door_y0), ipx(IN_L) + 5, ipy(door_y1), "#ffffff", 12)
add(f'<path d="M{ipx(IN_L) + 5},{ipy(door_y1)} L{ipx(IN_L) + 5 + 0.65 * S},{ipy(door_y1)} '
    f'A{0.65 * S},{0.65 * S} 0 0 1 {ipx(IN_L) + 5},{ipy(door_y0)}" fill="none" stroke="#1f2933" '
    f'stroke-width="2" stroke-dasharray="6 4"/>')
line(ipx(IN_L) + 5, ipy(door_y1), ipx(IN_L) + 5 + 0.65 * S, ipy(door_y1), "#1f2933", 4)
txt(ipx(IN_L) + 0.34 * S, ipy(door_y0) + 48, "Puerta trasera", 16, "middle", "bold")
txt(ipx(IN_L) + 0.34 * S, ipy(door_y0) + 68, "0.65 × 1.75 m", 15, "middle")
add(f'<circle cx="{ipx(IN_L - 0.10)}" cy="{ipy(IN_W - 0.08)}" r="11" fill="#d32f2f" stroke="#1f2933" stroke-width="2"/>')
callout(ipx(IN_L - 0.10), ipy(IN_W - 0.08), ipx(IN_L - 0.10) + 50, pym(W_BOX) - 42, "Extintor", 15)
# cotas planta
dim_h(bx, bx + L_BOX * S, PY_SERV + 70, "2.00 m exterior (1.93 interior)", ext_from=PY_SERV + 4)
dim_h(bx, axp, PY_SERV + 112, "1.20 m al eje", size=16)
dim_v(pxm(L_TONGUE + L_BOX) + 150, pym(W_BOX), pym(0), "1.25 m", side="right", ext_from=pxm(L_TONGUE + L_BOX) + 5)
dim_v(ipx(0.20) + 0, ipy(D_SERV), ipy(0), "0.45", side="left", size=15)

# leyenda (derecha de la planta)
lx, ly, lw, lh = 1210, 1060, 560, 650
panel(lx, ly, lw, lh, "UBICACIÓN: POR QUÉ ASÍ")
items = [
    ("#fde2c8", "Cocción al frente, bajo campana:", "lejos de la puerta y del cliente;"),
    (None, "", "el calor no sale por la ventana."),
    ("#ffd54f", "Gas afuera, en la lanza:", "línea corta a la plancha y peso"),
    (None, "", "adelante (ayuda al peso en lanza)."),
    ("#e0e6eb", "Mesón bajo la ventana:", "despacho y armado de cara al cliente."),
    ("#d7ecfb", "Lavamanos junto a la puerta:", "lejos de la freidora (agua + aceite)."),
    (None, "", "Bidones 2 × 20 L limpia/gris debajo."),
    ("#ffffff", "Frigobar delante del eje:", "no choca con el paso de rueda."),
    ("#ffffff", "Pared posterior libre abajo:", "solo repisa mural → pasillo 0.53 m."),
    ("#d32f2f", "Extintor junto a la salida:", "PQS 2 kg + manta ignífuga."),
]
yy = ly + 92
for color, a, b in items:
    if color:
        rect(lx + 22, yy - 17, 22, 22, color, "#1f2933", 1.5)
        txt(lx + 56, yy, a, 17, "start", "bold")
        yy += 24
    txt(lx + 56, yy, b, 16, "start", "normal", "#3e4c59")
    yy += 34
txt(lx + 22, ly + lh - 24, "Centro del eje a 1.20 m del frente (60 % del largo).", 15, "start", "normal", "#52606d", True)

# ---------------------------------------------------------------------------- 4. errores y notas
nx, ny, nw, nh = 30, 1730, 880, 855
panel(nx, ny, nw, nh, "4 · QUÉ ESTABA MAL EN EL PLANO ORIGINAL")
errs = [
    ("El ancho interior no alcanza:", "0.40 cocción + 0.45 pasillo + 0.45 mesón = 1.30 m,",
     "más que la caja (1.25 m). Interior real ≈ 1.18 m."),
    ("Pasillo de 0.45 m:", "muy angosto para trabajar. Mínimo 0.50–0.60 m.", ""),
    ("Mesón \"2.00 × 0.45 m\":", "2.00 m es el largo EXTERIOR; adentro dice 1.00 m.", "Se contradice y no cabe."),
    ("Puerta \"trasera\":", "en la vista 3D está adelante, junto a la lanza.", "Va atrás, lejos de la moto/vehículo."),
    ("\"Altura interior 1.90 m\":", "1.90 es la caja exterior. Interior ≈ 1.80 m.", ""),
    ("Ventana:", "la cota vertical dice 1.40 m (es 0.85). Con alféizar a", "0.98 + 0.85 queda pegada al techo → 0.75 m."),
    ("Gas dentro de la cabina, en el piso:", "el gas licuado es más pesado que el aire y se", "acumula abajo. Va afuera, en caja ventilada."),
    ("Faltan:", "campana/extractor, extintor, pasos de rueda,", "separación entre freidora y lavamanos."),
    ("Peso \"145 kg vacío\":", "irreal en acero. Estimado ≈ 205 kg vacío", "y ≈ 370 kg cargado (ver tabla)."),
]
yy = ny + 86
for k, (a, b, c) in enumerate(errs):
    add(f'<circle cx="{nx + 34}" cy="{yy - 6}" r="13" fill="#c62828"/>')
    txt(nx + 34, yy, str(k + 1), 15, "middle", "bold", "#ffffff")
    txt(nx + 58, yy, a, 18, "start", "bold")
    txt(nx + 58, yy + 23, b, 16, "start", "normal", "#3e4c59")
    if c:
        txt(nx + 58, yy + 44, c, 16, "start", "normal", "#3e4c59")
    yy += 78 if c else 56

# peso y recomendaciones
mx, my, mw, mh = 930, 1730, 840, 855
panel(mx, my, mw, mh, "5 · PESO ESTIMADO Y ESTRUCTURA")
rows = [
    ("Chasis + lanza (50×30×1.5, ~12 m)", "22"), ("Jaula 25×25×1.2 (~38 m)", "33"),
    ("Paneles ACM 3 mm (~12 m²)", "55"), ("Piso terciado + plancha aluminio", "30"),
    ("Eje de torsión + 2 ruedas 13\"", "30"), ("Forro interior, aislación, ventana", "15"),
    ("Estabilizadores, rueda jockey, enganche", "20"),
    ("VACÍO (acero)", "≈ 205"),
    ("Plancha + freidora + campana", "35"), ("Frigobar", "20"),
    ("Agua 2 × 20 L + lavamanos", "48"), ("Gas 5 kg lleno + caja", "15"),
    ("Mesones, menaje, insumos", "45"), ("CARGADO", "≈ 370"),
]
yy = my + 84
for a, b in rows:
    bold = a.startswith(("VACÍO", "CARGADO"))
    if bold:
        rect(mx + 20, yy - 22, mw - 40, 32, "#fff3cd", "#e0a800", 1.5)
    txt(mx + 34, yy, a, 17, "start", "bold" if bold else "normal")
    txt(mx + mw - 34, yy, b + " kg", 17, "end", "bold" if bold else "normal")
    yy += 34
yy += 10
recs = [
    "• Eje con capacidad ≥ 500 kg (margen sobre 370 kg).",
    "• Largueros 50×30×2.0 mm; lanza 60×40×2.0 mm.",
    "• Travesaños cada 0.50 m como máximo (apoyo del piso).",
    "• Peso en la lanza: 7–10 % del total. Agua y frigobar",
    "\u00a0\u00a0\u00a0cerca del eje; gas y cocina adelante.",
    "• Jaula en aluminio 25×25×1.5: ahorra ≈ 15–20 kg.",
]
for r in recs:
    txt(mx + 30, yy, r, 16, "start", "normal", "#1f2933")
    yy += 26
rect(mx + 20, yy - 6, mw - 40, 104, "#fdecea", "#c62828", 2, rx=6)
txt(mx + 34, yy + 20, "⚠ OJO CON LA MOTO", 18, "start", "bold", "#c62828")
txt(mx + 34, yy + 44, "≈ 370 kg y 2.25 m de alto es demasiado para la mayoría de las motos.", 15, "start")
txt(mx + 34, yy + 66, "Revisa el manual de tu moto y la ley de tránsito de tu país;", 15, "start")
txt(mx + 34, yy + 88, "si no lo permiten, remólcalo con auto o cuatrimoto.", 15, "start")

add("</svg>")
here = os.path.dirname(os.path.abspath(__file__))
with open(os.path.join(here, "plano_corregido.svg"), "w", encoding="utf-8") as f:
    f.write("\n".join(out))
print("ok")
