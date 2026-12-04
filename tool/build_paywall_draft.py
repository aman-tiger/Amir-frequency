"""Prepare an offline Qonversion design draft. Never writes to Qonversion."""
import copy
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DEST = ROOT / 'design/qonversion'
baseline = json.loads((DEST / 'baseline.json').read_text())
config = copy.deepcopy(baseline['configs'])
# Existing product actions, price placeholders, default selection and offers remain intact.
copy_by_locale = {
'en-US': ['Unlock your sound experience', 'Choose a sound for the moments that matter to you.', 'What’s included', 'Full frequency collection', 'Sound playback controls', 'Speaker tone tools', 'Review your selected plan before confirming.'],
'ru-RU': ['Откройте мир звука', 'Подберите звук для важных вам моментов.', 'Что включено', 'Полная коллекция частот', 'Управление воспроизведением', 'Инструменты звуковых тонов', 'Проверьте выбранный тариф перед подтверждением.'],
'es-ES': ['Descubre tu experiencia sonora', 'Elige un sonido para tus momentos.', 'Qué incluye', 'Colección completa de frecuencias', 'Controles de reproducción', 'Herramientas de tonos', 'Revisa el plan elegido antes de confirmar.'],
'es-MX': ['Descubre tu experiencia sonora', 'Elige un sonido para tus momentos.', 'Qué incluye', 'Colección completa de frecuencias', 'Controles de reproducción', 'Herramientas de tonos', 'Revisa el plan elegido antes de confirmar.'],
'pt-BR': ['Descubra sua experiência sonora', 'Escolha um som para seus momentos.', 'O que está incluído', 'Coleção completa de frequências', 'Controles de reprodução', 'Ferramentas de tons', 'Confira o plano escolhido antes de confirmar.'],
'fr-FR': ['Découvrez votre univers sonore', 'Un son pour les moments qui comptent.', 'Ce qui est inclus', 'Collection complète de fréquences', 'Commandes de lecture', 'Outils de tonalité', 'Vérifiez le forfait choisi avant de confirmer.'],
'de-DE': ['Entdecke dein Klangerlebnis', 'Wähle einen Klang für deine besonderen Momente.', 'Das ist enthalten', 'Vollständige Frequenzsammlung', 'Wiedergabesteuerung', 'Werkzeuge für Testtöne', 'Prüfe den gewählten Tarif vor der Bestätigung.'],
'it-IT': ['Scopri la tua esperienza sonora', 'Un suono per i momenti che contano.', 'Cosa è incluso', 'Collezione completa di frequenze', 'Controlli di riproduzione', 'Strumenti per i toni', 'Controlla il piano scelto prima di confermare.'],
'tr-TR': ['Ses deneyimini keşfet', 'Önemli anların için bir ses seç.', 'Neler dahil', 'Tüm frekans koleksiyonu', 'Oynatma kontrolleri', 'Ton araçları', 'Onaylamadan önce seçtiğin planı incele.'],
'ko-KR': ['나만의 소리 경험을 시작하세요', '소중한 순간에 함께할 소리를 선택하세요.', '포함된 기능', '전체 주파수 컬렉션', '소리 재생 제어', '톤 도구', '확인하기 전에 선택한 요금제를 검토하세요.'],
'zh-CN': ['开启你的声音体验', '为重要的时刻选择一个声音。', '包含内容', '完整频率合集', '声音播放控制', '音调工具', '确认前请查看所选方案。'],
'ja-JP': ['サウンド体験を始めましょう', '大切なひとときに合う音を選びましょう。', '含まれる機能', 'すべての周波数コレクション', 'サウンド再生コントロール', 'トーンツール', '確定する前に選択したプランをご確認ください。'],
}
ids = ['ics5m', 'ismgw', 'i9he', 'izfqh', 'iykyx', 'i267x', 'i5nj2']
texts = {locale: dict(zip(ids, values)) for locale, values in copy_by_locale.items()}
texts['en-US']['ijz65'] = texts['en-US']['ics5m']
for source in config['dataSources']:
    if source['id'] == 'localization':
        for record in source['records']:
            record.update(texts[record['id']])
            record['ijz65'] = record['ics5m']

def walk(value):
    if isinstance(value, dict):
        yield value
        for child in value.values():
            yield from walk(child)
    elif isinstance(value, list):
        for child in value:
            yield from walk(child)

original_nodes = {n.get('attributes', {}).get('id'): n for n in walk(baseline['configs']['pages']) if 'attributes' in n}
for node in walk(config['pages']):
    element_id = node.get('attributes', {}).get('id')
    # Existing trial badge selected a nonexistent alias. Keep it on the same
    # displayed yearly product rather than creating/changing a tariff.
    if element_id in ['ia3fq','iwpkc'] and node.get('actionValue') == 'annual':
        node['actionValue'] = 'year_premium'
    if element_id in texts['en-US']:
        node['content'] = texts['en-US'][element_id]
        if 'text-content' in node: node['text-content'] = node['content']

# Remove layout fragility: sticky offsets, negative margins, fixed desktop widths.
for rule in config['styles']:
    style = rule.get('style', {})
    for key in ['position','top','bottom','left','right','height','min-height']:
        style.pop(key, None)
    if str(style.get('margin', '')).startswith('-'): style.pop('margin')
    if 'width' in style and style['width'] not in ['100%', 'auto', 'fit-content']:
        style['max-width'] = style['width']; style['width'] = '100%'
    for key in ['font-family','font-weight','letter-spacing']:
        style.pop(key, None)

styles = {
'#iakl': {'background':'#101216','color':'#f5f8f7','font-family':'system-ui, sans-serif','font-size':'16px','line-height':'1.5','padding':'24px','box-sizing':'border-box','border-radius':'0','display':'flex','gap':'24px','align-items':'stretch','justify-content':'flex-start','overflow-x':'hidden','height':'auto','min-height':'100vh','overflow-y':'visible'},
'#imbom': {'margin':'0','gap':'20px','align-items':'stretch'},
'#idgyo': {'align-self':'flex-end','width':'48px','min-height':'48px','max-width':'48px','display':'flex','align-items':'center','justify-content':'center'},
'#izj7n': {'width':'24px','height':'24px'},
'#iljw': {'display':'none'},
'#ita5k': {'gap':'12px','width':'100%','max-width':'500px','align-items':'flex-start'},
'#ixwdq': {'display':'flex','background':'transparent','width':'100%','height':'auto','max-width':'100%','padding':'0','border-radius':'0'},
'#ics5m': {'font-size':'32px','line-height':'1.15','font-weight':'700','text-align':'left','overflow-wrap':'anywhere'},
'#ismgw': {'font-size':'16px','line-height':'1.5','text-align':'left','color':'#bac4c4','max-width':'100%'},
'#idzh6': {'gap':'16px','padding':'0','width':'100%','max-width':'500px'},
'#i9he': {'font-size':'15px','font-weight':'600','color':'#72dcc6','margin-top':'0'},
'#ix6jv': {'display':'flex','gap':'13px'},
'#ie14c': {'display':'none'},
'#ii43': {'display':'none'},
'#in1dg': {'display':'flex','flex-wrap':'wrap','width':'100%','gap':'4px','justify-content':'flex-start'},
'#ijgzq': {'display':'flex','flex-wrap':'wrap','width':'100%','gap':'4px','justify-content':'flex-start'},
'#iyctu': {'display':'none'},
'#izvtm': {'display':'flex','flex-wrap':'wrap','justify-content':'center','gap':'12px','width':'100%','padding':'0'},
'#icres': {'display':'flex','gap':'13px'},
'#i7fjd': {'display':'none'},
'#irc0s': {'gap':'16px','width':'100%','max-width':'500px'},
'#ixngo': {'background':'#72dcc6','color':'#101216','min-height':'56px','height':'auto','max-width':'100%','width':'100%','border-radius':'18px','padding':'16px','box-sizing':'border-box','display':'flex'},
'#i5vyt': {'font-size':'17px','font-weight':'700','text-align':'center'},
'#ia3fq': {'background':'#25453e','color':'#a0f0dd','position':'static','align-self':'flex-start','border-radius':'8px','padding':'4px 8px','font-size':'13px','height':'auto','width':'auto','margin':'0','display':'inline-flex'},
'#iwpkc': {'color':'#a0f0dd','font-size':'13px','position':'static','margin':'0','padding':'0','line-height':'20px'},
'#i5nj2': {'font-size':'14px','line-height':'1.5','color':'#bac4c4','text-align':'center'},
}
for element in ['i16ri','i6aml']:
    styles['#'+element]={'background':'#1b1f27','border':'1px solid #465455','border-radius':'18px','padding':'18px','box-sizing':'border-box','min-height':'80px','height':'auto','width':'100%','display':'flex','flex-direction':'column','align-items':'flex-start','gap':'8px'}
for element in ['idi9r','i2s4r','isngk','ic4di','idb4v','ibwo4']:
    styles['#'+element]={'color':'#f5f8f7','font-size':'16px','line-height':'1.4','overflow-wrap':'anywhere'}
for element in ['itqjo','itqjo-2','itqjo-3','iznzg','i42hu','idt2n']:
    styles['#'+element]={'color':'#bac4c4','font-size':'14px','line-height':'1.5'}
for element in ['ik0il','iha96','i53oo']:
    styles['#'+element]={'background':'transparent','padding':'8px','height':'auto','min-height':'44px','width':'auto','border-radius':'0'}
for selector, style in styles.items():
    config['styles'].append({'selectors':[selector], 'style':style})

# Preserve original native dispatcher/actions and SDK product binding. Text-only
# replacements are mirrored in the export, including its localization records.
content = copy.deepcopy(baseline['content'])
html = content['EN'].replace('"actionValue":"annual"', '"actionValue":"year_premium"')
for element_id, value in texts['en-US'].items():
    node = original_nodes.get(element_id, {})
    old = node.get('content')
    if isinstance(old,str) and old: html = html.replace(old, value)
for locale, mapping in texts.items():
    old_records = next(s['records'] for s in baseline['configs']['dataSources'] if s['id']=='localization')
    record = next((r for r in old_records if r['id']==locale),{})
    for element_id,value in mapping.items():
        old = record.get(element_id)
        if old: html = html.replace(json.dumps(old,ensure_ascii=False),json.dumps(value,ensure_ascii=False))
css='\n'.join(selector+'{'+''.join(k+':'+str(v)+' !important;' for k,v in style.items())+'}' for selector,style in styles.items())
css+='\n*{box-sizing:border-box} html,body{height:auto!important;min-height:100%;overflow-y:auto!important;overflow-x:hidden} #i16ri.select-product,#i6aml.select-product{border:2px solid #72dcc6 !important;background:#192c2a!important} @media(max-width:360px){#iakl{padding:16px !important}#ics5m{font-size:28px !important}}'
html = html.replace('</head>', '<style>'+css+'</style></head>')
content['EN']=html
result={'name':'Sound access — guided-v1 — LOCAL DRAFT', 'default_lang':baseline['screen']['default_lang'], 'configs':json.dumps(config,ensure_ascii=False), 'content':content}
(DEST/'draft.json').write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n')
preview=html.replace('{{products.weekly_premium.price}}','{Store price}').replace('{{products.year_premium.price}}','{Store price}')
preview=preview.replace('</body>', '<script>document.getElementById("i6aml").classList.add("select-product")</script></body>')
preview=preview.replace('</head>', '<style>body::before,body::after{display:none!important}html,body{background:#101216!important}</style></head>')
(DEST/'preview.html').write_text('\n'.join(line.rstrip() for line in preview.splitlines()).rstrip()+'\n')
print('Prepared offline draft and HTML. No remote writes.')
