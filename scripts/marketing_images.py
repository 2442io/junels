# App-Bilder (Workflow „Marketing-Bilder“, m_…_de.png / m_…_en.png) -> WebP für die Webseite
# Aufruf: python3 scripts/marketing_images.py <Ordner mit PNGs> <server/agent-api/vN/app/img>
import os
import sys

from PIL import Image

src, dst = sys.argv[1], sys.argv[2]
# nur die Bilder, die die Webseite zeigt (Site.php: home)
NAMES = ['m_start', 'm_way', 'm_quick', 'm_pilot_report', 'm_weather', 'm_chat', 'm_cards', 'm_results',
         'm_tasks', 'm_flow', 'm_watch', 'm_skills', 'm_talk', 'm_guide', 'm_team', 'm_standup', 'm_desktop_start', 'm_desktop_guide', 'm_desktop_agent']
for f in os.listdir(dst):
    if f.startswith('m_') and f.endswith('.webp') and not f.startswith('m_over'):  # m_over kommt aus dem Hände-Test (Emulator)
        os.remove(os.path.join(dst, f))
for n in NAMES:
    for lang in ('en', 'de'):
        raw = Image.open(f'{src}/{n}_{lang}.png').convert('RGBA')
        # die Leiste am Mac ist durchscheinend: auf dunklem Schiefer statt auf Weiß
        im = Image.new('RGBA', raw.size, (58, 65, 80, 255))
        im.alpha_composite(raw)
        im = im.convert('RGB')
        if im.width > 1800:
            im = im.resize((im.width * 2 // 3, im.height * 2 // 3), Image.LANCZOS)
        elif im.width <= 800:
            im = im.resize((600, im.height * 600 // im.width), Image.LANCZOS)
        out = f'{dst}/{n}_{lang}.webp'
        im.save(out, 'WEBP', quality=82, method=6)
        print(n, lang, im.size, os.path.getsize(out) // 1024, 'KB')
