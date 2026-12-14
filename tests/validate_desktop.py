"""Check translated interface strings and camera guide timing across the two native apps."""
import ast
import json
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[1]
WPF = ROOT / 'windows/Builder/Assets'
MAC = ROOT / 'macos'
LANGS = ['en', 'zh-Hans', 'zh-Hant']


def load(path):
    return json.loads(path.read_bytes())


def require(ok, message):
    if not ok:
        raise ValueError(message)


def composite(text):
    positions = iter(range(32))
    def field(m):
        index = int(m[1])-1 if m[1] else next(positions)
        return '{' + str(index) + '}'
    return re.sub(r'%(?:(\d+)\$)?(?:lld|ld|d|@|lf|f)', field, text)


def main():
    strings = load(WPF/'Strings.json')
    platform = load(WPF/'Windows.json')
    mac = load(MAC/'Resources/Localizable.xcstrings')['strings']
    require(strings and not strings.keys() & platform.keys(), 'WPF duplicate translation')
    for key, values in strings.items():
        translations = mac[key]['localizations']
        expected = []
        singular = None
        for lang in LANGS:
            value = translations.get(lang, {}).get('stringUnit', {}).get('value', key if lang=='en' else '')
            if lang == 'en' and '%#@count@' in value:
                count = translations[lang]['substitutions']['count']
                form = count['variations']['plural']
                fmt = '%' + str(count['argNum']) + '$' + count['formatSpecifier']
                def variant(kind):
                    return value.replace('%#@count@', form[kind]['stringUnit']['value'].replace('%arg', fmt))
                singular = composite(variant('one'))
                value = variant('other')
            expected.append(composite(value))
        if singular is not None:
            expected.append(singular)
        require(values == expected, 'Desktop translation mismatch for ' + key)
    for key, values in (platform | load(WPF/'Camera.json')).items():
        require(len(values)==3 and all(values), 'Missing desktop translation for '+key)
    guide = load(WPF/'design.json')['guide']
    require(guide['languages']==LANGS, 'Guide locales differ')
    scenes = (MAC/'Sources/Z8PatchBuilder/GuideScenes.swift').read_text(encoding='utf-8')
    timing = re.findall(r'^\s*\.(\w+): \(([\d.]+), (\[.*\])\),?$', scenes, re.M)
    groups = load(ROOT/guide['captionSource'])['features']
    require(len(groups)==len(timing)==len(guide['features'])==4, 'Guide group count')
    steps = 0
    for feature, clock, (name, duration, pairs) in zip(groups, guide['features'], timing):
        fid=feature['id']
        require(fid==clock['id'] and fid.replace('-','')==name.lower(), 'Group order: '+fid)
        require(float(duration)==clock['duration'], 'Duration: '+fid)
        bounds=ast.literal_eval(pairs)
        require(len(bounds)==len(clock['steps'])==len(feature['guide']), 'Step count: '+fid)
        for (start,end),step in zip(bounds,clock['steps']):
            require((start,end)==(step['from'],step['to']) and abs(step['keyTime']-(end-0.45))<1e-6, 'Timeline: '+fid)
            steps+=1
        paths=[d['path'] for d in feature['docs']]+['docs/known-issues.md']
        require(len(paths)==len(set(paths)), 'Repeated help link: '+fid)
    print(json.dumps(dict(status='PASS', shared_strings=len(strings), languages=LANGS, groups=len(groups), guide_steps=steps)))


if __name__=='__main__':
    main()
