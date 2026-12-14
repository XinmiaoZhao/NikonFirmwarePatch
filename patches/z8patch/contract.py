"""Independent structural checks, using fixed firmware facts and group semantics.

No composer, assembler, linker or resource-generator imports.
"""
import struct
STRING_TABLES = 0x40A7C000   # shared language offset tables (E2: moved up from 0x40A70000)
STRING_TABLES_PHOTO = 0x40A88000   # with still-photo-tools (12-09 photo-resize labels: 48 KiB more text)


def verify_about(old, new, selected=None):
    """Follow the embedded pointers, independently of the composer's allocations."""
    base = 0x40160000

    def read(fmt, address):
        return struct.unpack_from('<'+fmt, new, address-base)

    def need(ok, what):
        if not ok:
            raise ValueError('About NFP: '+what)

    rows, events, n = struct.unpack_from('<QQH', new, 0x4bd5050)
    need(n == 45, 'Setup length')
    for i in range(44):
        j = i if i < 43 else i+1
        a = 0x3bf96d8 + i*44
        b = rows-base + j*44
        need(new[b:b+44] == old[a:a+44], 'stock row')
        need(read('Q', events+8*j) == struct.unpack_from('<Q', old, 0x3bf9e68+8*i), 'stock action')
    item = read('11I', rows + 43*44)
    need((item[0], item[6]) == (3263, 0x383f), 'title or item')
    parent, = read('Q', events+43*8)
    for j in range(59):
        event, action, guard, target = struct.unpack_from('<4Q', old, 0x3c24120+j*32)
        if event in (0x286, 0x28b, 0x29f, 0x2ae):
            action, target = 0x40ba0058, 0x701
        need(read('4Q', parent+j*32) == (event, action, guard, target), 'entry event')
    for pc, target in ((0x403af654, 0x40ba0000), (0x403db694, 0x40ba0020)):
        word, = read('I', pc)
        need(word >> 26 == 5 and pc+4*(word & 0x3ffffff) == target, 'state dispatch')
    state = read('12Q', 0x40ba0100)
    need(state[0] == 0x7010002 and state[1] == 0xa028f4d20, 'private state')
    need(read('5Q', state[5]) == (0x403b1ba8, 0x4056c954, 0x403b2210, 0x4056c958, 0x4056c960), 'callbacks')
    flags, layout, target, pointers, count = read('4QH', state[10])
    need(flags == 0x80008008 and count == 1, 'non-list information page')
    control = read('11I', target)
    ids = {control[6]}
    need(control == (0, 65535, 65535, 0, 0x400, 65535, 0x3ad5, 0, 0xffffffff, 0xffffffff, 0),
         'invisible navigation target')
    ptr, = read('Q', pointers)
    exits = (0x27e, 0x27f, 0x285, 0x286, 0x28b, 0x2a0, 0x2ae, 0x306)
    for j, key in enumerate(exits):
        actual = read('4Q', ptr+32*j)
        expected = struct.unpack_from('<4Q', old, 0x3c45ba0+32*(0,1,2,3,4,8,9,11)[j])
        need(actual == expected and actual[0] == key, 'exit-only event table')
    need(read('4Q', ptr+256) == (0x3bb,0,0,0x68c), 'end of events')
    need(read('17I',layout) == struct.unpack_from('<17I',old,0x3c07330), 'factory title bar')
    title = struct.unpack_from('<17I',old,0x3c07330+2*68)
    need(read('17I',layout+68) == (3263,*title[1:]), 'factory title style and position')
    layout += 2*68
    previous = 56
    for j, ident in enumerate((3271, 3272, 3276, 3264, 3273, 3274, 3275, 3277)):
        widget = read('17I', layout+68*j)
        left, top, right, bottom = read('4H', layout+68*j+24)
        need(widget[:6] == (ident,1,0,0,0,0) and widget[6:8] == widget[8:10], 'centered static text')
        need((left,right) == (76,720) and previous <= top < bottom <= 480, 'text rectangle')
        if ident in (3273, 3274, 3275, 3277):
            need(widget[10:12] == (23, 23), 'credit and URL grey')
        if ident == 3277:
            need((top, bottom) == (424, 466), 'URL position')
        previous = bottom
        need(widget[12:14] == (0,0) and widget[14:] == (0xeca+j,0,0), 'black text background')
    back = struct.unpack_from('<17I',old,0x3c07330+60*68)
    need(read('17I',layout+8*68) == back, 'stock back button')
    need(not any(read('17I',layout+9*68)), 'end of controls')
    # The Chinese template must keep the same event handlers and title.
    cn = read('12Q', 0x40ba1800)
    need(cn[:10] == state[:10] and cn[11] == state[11], 'Chinese page state')
    standard = read('10Q', state[10])
    mixed = read('10Q', cn[10])
    need(mixed[0] == standard[0] and mixed[2:] == standard[2:], 'Chinese page controls')
    need(read('85I',mixed[1]) == read('85I',layout-2*68), 'Chinese header and first three rows')
    ptr = mixed[1] + 5*68
    runs = []
    while len(runs) < 5:
        w = read('17I', ptr)
        if w[0] == 3273:  # first credit line
            break
        n = w[0]-3265
        left, top, right, bottom = read('4H', ptr+24)
        need(0 <= n < 5 and w[1:6] == (1,0,0,0,0) and w[6:8] == w[8:10], 'mixed text run')
        need(w[10:] == (56,56,0,0,0xed2+n,0,0), 'mixed text style')
        need((top,bottom) == (219,261) and 76 <= left < right <= 720, 'mixed text bounds')
        need(right-left == (84,62,84,94,84)[n], 'mixed text advance')
        if runs:
            need(runs[-1][0] < n and left-runs[-1][2] == (-8 if n == 4 else 18), 'mixed text spacing')
        runs.append((n,left,right))
        ptr += 68
    active = [r[0] for r in runs]
    need(active and (3 in active) == (4 in active), 'RAW and its translation')
    if selected is not None:
        need(active == [i for i, on in enumerate(selected) if on], 'mixed text selection')
    need(runs[0][1]+runs[-1][2] == 796, 'mixed text centering')
    need(read('102I',ptr) == read('102I',layout+4*68), 'Chinese credits, URL and back button')
    classes = bytearray(old[0x30aa3cc:0x30aa3cc+3279])
    need(not set(classes).intersection((7,14)), 'reserved text classes')
    for ident in (3266,3268,3271,3272,3273,3274,3275,3276):
        classes[ident] = 7
    classes[3277] = 14
    need(new[0x30aa3cc:0x30aa3cc+3279] == classes, 'string font classes')
    fonts = read('18Q', 0x42ad70f8)
    need(fonts == struct.unpack_from('<18Q', old, 0x29770f8), 'font table pointers')
    for index, address in enumerate(fonts):
        start = address - base
        expected = old[start:start+288]
        if index == 14:
            expected = bytes([18,24,100,100,0,0,0,0])*36
        if index == 7:
            expected = bytearray(old[0x2975cb0:0x2975dd0])
            expected[64:80] = bytes([16,36,75,100,0,0,0,0])*2
        need(new[start:start+288] == expected, 'font metrics for class '+str(index))
    # Check that no concurrently selected feature used an About control.
    for i in range(1491):
        ptr, ev, total = struct.unpack_from('<QQH', new, 0x4bc2c20 + 80*i)
        if not ptr or not ev:
            continue
        for j in range(total):
            control, = read('I', ptr + j*44 + 24)
            need(control not in ids and (control != item[6] or (i, j) == (935, 43)), 'control collision')


def verify_contract(old,new,features):
    def need(ok,message):
        if not ok:raise ValueError('Composition contract: '+message)
    base=0x40160000
    read=lambda image,fmt,at:struct.unpack_from(fmt,image,at)
    framing = quality = 'video-recording' in features
    log, photo, raw = (s in features for s in ('log-colour','still-photo-tools','raw-precapture'))
    video=framing or quality or log
    if video:
        rows,events,count=read(new,'<QQH',0x4BCC2C0)
        need((rows,events,count)==(0x40A30000,0x40A31000,45 if quality else 44),'video menu allocation/count')
        ids=[read(new,'<I',rows-base+44*i+24)[0] for i in range(count)]
        original=[read(old,'<I',0x3AA4758+44*i+24)[0] for i in range(44)]
        need(len(ids)==len(set(ids)) and set(ids)==set(original)|({0x315A} if quality else set()),'video menu items')
        if log:need(ids.index(0x2E38)==ids.index(0x2FC1)+1,'Log after file type')
        if quality:need(ids.index(0x311B)==ids.index(0x3118)+1 and ids.index(0x315A)==ids.index(0x311B)+1,'quality rows order')
        for enabled,site,item,load in ((log,0x40572940,0x2E38,0x40572930),(quality,0x4057295C,0x311B,0x4057294C),(framing,0x40572978,0x310F,0x40572968)):
            need(new[load-base:load-base+4]==old[load-base:load-base+4],f'original hidden-item identity {item:#x}')
            need(new[site-base:site-base+4]==(bytes.fromhex('02008052') if enabled else old[site-base:site-base+4]),f'visibility {item:#x}')
        mask=read(new,'<I',0x40980F00-base)[0]
        need(mask==int(framing)+2*int(quality)+4*int(log),'shared feature mask')
        ptrs=read(new,'<4Q',0x40980F08-base)
        need([bool(p) for p in ptrs]==[quality,quality,framing,log],'shared callback presence')
        need(0x40980000<=read(new,'<Q',0x4BF3A80)[0]<0x40980F00,'shared refresh entry')
    else:
        need(new[0x4BCC2B0:0x4BCC300]==old[0x4BCC2B0:0x4BCC300],'photo-only video page preservation')
        need(new[0xEB62EC:0xEB62F0]==old[0xEB62EC:0xEB62F0],'photo-only bank preservation')
    # 36 offset arrays: native text offsets are byte-for-byte retained, added IDs
    # are present exactly for their selected modules. String IDs stay fixed across masks.
    ranges=[(3137,3142,framing),(3142,3147,photo),(3147,3153,quality),
            (3153,3161,framing),(3161,3217,quality),(3217,3225,log),(3225,3234,framing),(3234,3238,photo),(3238,3250,photo),(3250,3251,photo),(3251,3263,photo)]
    selected = (framing, log, photo, raw, raw)
    verify_about(old, new, selected)
    entries=3279
    tables=STRING_TABLES_PHOTO if photo else STRING_TABLES
    for language in range(36):
        table=read(new,'<Q',0x311C5A0+8*language)[0]
        original_table=read(old,'<Q',0x311C5A0+8*language)[0]
        need(table==tables+language*entries*4,'language table position')
        offsets=read(new,f'<{entries}i',table-base)
        need(offsets[:3137]==read(old,'<3137i',original_table-base),'native string offsets')
        blob=read(new,'<Q',0x387AF58+8*language)[0]
        for lo,hi,enabled in ranges:
            if hi>entries-1:continue
            for ident in range(lo,hi):
                a,b=blob+offsets[ident],blob+offsets[ident+1]
                need(0x40A50000<=a<=b<=tables,'added string bounds')
                need(bool(b-a)==enabled,'selected string presence')
                new[a-base:b-base].decode('utf-16le')
        title = {8:'关于NFP', 9:'關於NFP'}.get(language, 'About NFP')
        words = {8: ('视频','Log','照片','RAW ','预拍'), 9: ('短片','Log','相片','RAW ','預拍')}
        if language in words:
            texts = [title, ''] + [word if on else '' for word,on in zip(words[language],selected)]
        else:
            groups = '  '.join(word for word,on in zip(('Video','Log','Photo','RAW Pre'),selected[:4]) if on)
            texts = [title, groups, '', '', '', '', '']
        for ident, expected in enumerate(texts, 3263):
            a,b=blob+offsets[ident],blob+offsets[ident+1]
            need(0x40a50000 <= a <= b <= tables and new[a-base:b-base].decode('utf-16le') == expected,
                 'localized About title and selection')
        need(blob+offsets[3271]==0x40ba2000 and blob+offsets[3276]==0x40ba20be
             and blob+offsets[3277]==0x40ba20da and blob+offsets[3278]==0x40ba212c, 'About shared text bounds')
        need(new[blob+offsets[3277]-base:blob+offsets[3278]-base].decode('utf-16le') ==
             'github.com/XinmiaoZhao/NikonFirmwarePatch', 'About repository address')
        for ident, expected in enumerate(('NikonFirmwarePatch','Z8 C 3.11   NFP 0.5.2',
                                          '(C) 2026 Xinmiao Zhao','and contributors','Patch: GPL-3.0-only'), 3271):
            a,b=blob+offsets[ident],blob+offsets[ident+1]
            need(new[a-base:b-base].decode('utf-16le')==expected, 'About project text')
        if photo and language in (8,9):
            expected = ('RAW不裁切', 'RAW不裁剪')[language-8]
            need(new[blob+offsets[3250]-base:blob+offsets[3251]-base] == expected.encode('utf-16le'),
                 'Uncropped RAW menu label')
    need(new[0xa3f7c0:0xa3f7d0] == old[0xa3f7c0:0xa3f7d0], 'Unexpected language write targets')
    for addr in (0x407c6864,0x407c8f78,0x407c9004,0x40c9fbb8,0x40c9fc68,0x40ca14b4,0x40e82634):
        pos=addr-base
        need(new[pos:pos+4]==old[pos:pos+4], 'Unexpected observer hook')
    loader=read(new,'<II',0x1024D8C)
    end=((loader[0]>>5)&65535)|(((loader[1]>>5)&65535)<<16)
    need(end==0x40BA3000 and not any(new[0xa44000:0xa44060]), 'About resources and private RAM')
    need((new[0xE0FE90:0xE0FE94]!=old[0xE0FE90:0xE0FE94])==raw,'pre-capture hook ownership')
    for va in (0x40EC8D24,0x40EC8D28,0x406C2304,0x410B7C64):
        at = va-base
        need((new[at:at+4]!=old[at:at+4])==photo,'photo capture hook ownership')
    for state, present in ((0xAB,photo),(0x17D,quality)):
        pos = 0x4BFFCC0+96*state
        for delta in (40,80):
            need((new[pos+delta:pos+delta+8]!=old[pos+delta:pos+delta+8])==present,'submenu ownership')
    if photo:
        need(end>=0x40BA0000,'crop data and zero-state loader floor')
        need(read(new,'<Q',0x4DA1288)[0]==0x40B91040,'fixed C-low geometry pointer')
        need(read(new,'<H',0x40B91040-base+10)[0]==576,'fixed crop height')
        groups = read(new,'<II',0x40B80000-base+44*2)
        need(groups[0]==3238 and read(new,'<I',0x40B80000-base+44*5)[0]==3239,'crop label references')
        for row,icon in ((5,0x7110),(6,0x7111)):
            need(read(new,'<I',0x40B80000-base+44*row+20)[0]==icon,'still menu icon')
        need(read(new,'<H',0x40B84000-base+0x140)[0]==0x100,'still icon descriptors')
        need(read(new,'<H',0x4BD79D0+32)[0]==7,'crop menu row count')
        need(new[0x409ED000-base:0x409F0000-base]==bytes(0x3000),'pixel shift initial worker state')
    if log:need(end>=0x40B50000 and not any(new[0x40B0E000-base:0x40B0F100-base]),'Log private state initialized')
    if quality:need(new[0x40A40000-base]==0,'star force initially clear')
    if framing:need(not any(new[0x4097F000-base:0x40980000-base]),'AP state initialized')
    if framing:
        need(not any(new[0x4096F000-base:0x40970000-base]),'open-gate private state initialized')
        need(read(new,'<H',0x4B13000+0xA028C1690-0xA02808000)[0]==11,'video file type page: 11 rows')
    # v0.5.1, video recording only: the local movie output slot holds one 1280x848 NV12 frame, and both 4.1K 3:2
    # AF geometry calls enter the fix unit in the open-gate code tail. Without the group both stay stock.
    lo,hi=read(new,'<I',0x40CF4620-base)[0],read(new,'<I',0x40CF4630-base)[0]
    need(lo&0xFFE0001F==0x5280000D and hi&0xFFE0001F==0x72A0000D,'movie output slot instruction shape')
    need(((lo>>5)&65535)|(((hi>>5)&65535)<<16)==(0x18D800 if framing else 0x151800),'movie output slot size')
    for site in (0x41055AC0,0x410567DC):
        word=read(new,'<I',site-base)[0]
        target=site+(((word&0x3FFFFFF)^0x2000000)-0x2000000)*4
        need((word>>26==0x25 and target==0x40968000) if framing else new[site-base:site-base+4]==old[site-base:site-base+4],
             '4.1K 3:2 AF geometry entry')
    return dict(status='PASS',video_menu=video,language_tables=36,offsets_per_language=entries,about=True,
                exact_group_visibility=True,zero_state=True,loader_end=hex(end))
