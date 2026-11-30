#!/usr/bin/env python3
"""Visuels de la fiche Google Play : captures légendées et bannière 1024x500.
Entrée : store/screenshots/brut/*.png (1920x1080). Sortie : store/screenshots/legende/, store/feature_1024x500.png, store/icon_512.png."""
import os
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FONT_T = os.path.join(ROOT, "assets/fonts/Orbitron.ttf")
FONT_B = os.path.join(ROOT, "assets/fonts/Rajdhani-Bold.ttf")
CYAN = (34, 211, 238)
PINK = (244, 114, 182)
BG = (6, 10, 18)
CAPTIONS = {
    "1_defense": ("DÉFENDS TA BASE", "Tourelles, troupes et blindés contre des vagues d'aliens"),
    "2_production": ("FORME TON ARMÉE", "Soldats, snipers, chars, buggys… chaque unité a son rôle"),
    "3_clans": ("DES CLANS RIVAUX", "Des ruches aliens qui s'entretuent — à toi d'en profiter"),
    "4_assaut": ("BRISE LES BOUCLIERS", "Détruis les pylônes puis rase la Ruche-Mère"),
    "5_campagne": ("10 MISSIONS UNIQUES", "Escorte, libération, survie, capture, assaut final…"),
    "6_menu": ("JOUE EN COOP", "À deux en ligne ou en Wi-Fi local"),
}


def font(path, size):
    return ImageFont.truetype(path, size)


def caption(name):
    src = Image.open(os.path.join(ROOT, "store/screenshots/brut", name + ".png")).convert("RGB")
    w, h = src.size
    title, sub = CAPTIONS[name]
    band = 210
    out = Image.new("RGB", (w, h), BG)
    # la capture, réduite sous le bandeau
    k = (h - band) / h
    shot = src.resize((int(w * k), h - band), Image.LANCZOS)
    out.paste(shot, ((w - shot.width) // 2, band))
    d = ImageDraw.Draw(out)
    d.rectangle([0, 0, w, band], fill=BG)
    d.rectangle([0, band - 4, w, band], fill=CYAN)
    ft, fs = font(FONT_T, 72), font(FONT_B, 44)
    tw = d.textlength(title, font=ft)
    d.text(((w - tw) / 2, 38), title, font=ft, fill=CYAN)
    sw = d.textlength(sub, font=fs)
    d.text(((w - sw) / 2, 130), sub, font=fs, fill=(226, 232, 240))
    # bordure autour de la capture
    x0 = (w - shot.width) // 2
    d.rectangle([x0, band, x0 + shot.width - 1, h - 1], outline=(30, 41, 59), width=2)
    out.save(os.path.join(ROOT, "store/screenshots/legende", name + ".png"), optimize=True)


def feature():
    W, H = 1024, 500
    bg = Image.open(os.path.join(ROOT, "store/screenshots/brut/1_defense.png")).convert("RGB")
    bg = bg.crop((300, 300, 300 + 1500, 300 + 732)).resize((W, H), Image.LANCZOS)
    # dégradé sombre à gauche pour le titre
    grad = Image.new("L", (W, H))
    gd = ImageDraw.Draw(grad)
    for x in range(W):
        gd.line([(x, 0), (x, H)], fill=int(max(0, 235 - x * 0.42)))
    dark = Image.new("RGB", (W, H), BG)
    img = Image.composite(dark, bg, grad)
    d = ImageDraw.Draw(img)
    d.text((48, 120), "RTS", font=font(FONT_T, 92), fill=(241, 245, 249))
    d.text((48, 220), "DEFENSE", font=font(FONT_T, 92), fill=CYAN)
    d.rectangle([52, 335, 300, 340], fill=PINK)
    d.text((50, 352), "Récolte. Construis. Tiens la ligne.", font=font(FONT_B, 38), fill=(226, 232, 240))
    img.save(os.path.join(ROOT, "store/feature_1024x500.png"), optimize=True)


def icon():
    im = Image.open(os.path.join(ROOT, "assets/branding/icon.png")).convert("RGBA").resize((512, 512), Image.LANCZOS)
    im.save(os.path.join(ROOT, "store/icon_512.png"))


if __name__ == "__main__":
    for n in CAPTIONS:
        caption(n)
    feature()
    icon()
    print("ok")
