# python3 web/build.py : puts everything into one file, web/klodser.html, that opens in any browser.
import base64, os
os.chdir(os.path.dirname(os.path.abspath(__file__)))
read = lambda f: open(f, encoding='utf-8').read()
page = read('page.html')
font = base64.b64encode(open('font/figtree-latin-500-normal.woff2', 'rb').read()).decode()
for name, text in dict(FONT=font, OFL=read('font/LICENSE'), CORE=read('../src/core.js'), ROOMS=read('../src/rooms.js'), GL=read('gl.js'), SHADE=read('../src/shade.glsl')).items():
    assert '</script' not in text
    page = page.replace('%' + name + '%', text)
open('klodser.html', 'w', encoding='utf-8').write(page)
print('web/klodser.html', len(page), 'bytes')
