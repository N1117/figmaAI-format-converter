"""Run offline with python3 -B tests/mac.py [path-to-original-Figma-0.9.2]."""
import runpy, time, tempfile, json, shutil, sys
from pathlib import Path
from unittest.mock import patch
root=Path(__file__).resolve().parent.parent
tools=runpy.run_path(str(root/'mac/tools.py'))
with tempfile.TemporaryDirectory() as t:
    tmp=Path(t)
    stamp=time.time()
    a=tmp/'CES-4x-aaaaaaaa.layerport'
    ticket='lp7-'+'a'*32
    doc={'handoff':ticket,'created':int(time.time()*1000),'generator':'LayerPort 0.9.2','source':'figma',
         'boards':[{'imageScale':4,'w':800,'h':2000}],'assets':[{'data':'data'}]}
    def write():
        a.write_text(json.dumps(doc,separators=(',',':')))
    write()
    read=tools['read_ticket']
    assert read(a,stamp)[0]==ticket
    assert read(a,stamp+60) is None
    alias=tmp/'link-4x-aaaaaaaa.layerport'
    alias.symlink_to(a)
    assert read(alias,stamp) is None
    doc['handoff']='lp7-'+'b'*32;write()
    assert read(a,stamp) is None
    doc['handoff']=ticket
    doc['boards'][0]['imageScale']=3;write()
    assert read(a,stamp) is None
    doc['boards'][0]['imageScale']=4;write()
    a.write_bytes(a.read_bytes()[:-1]);assert read(a,stamp) is None
    print('Handoff filtering passed')
    install=tools['install']
    dest=tmp/'Figma-0.9.2'
    shutil.copytree(root/'plugin',dest)
    install(dest)
    (dest/'ui.html').write_text('custom')
    try:install(dest)
    except ValueError:pass
    else:raise AssertionError('overwrote customized plugin')
    assert (dest/'ui.html').read_text()=='custom'
    if len(sys.argv)>1:
        base=Path(sys.argv[1])
        shutil.rmtree(dest)
        shutil.copytree(base,dest)
        orig=tools['os'].replace
        def fail_second(src,dst):
            if src.name=='code.js':raise OSError('test')
            return orig(src,dst)
        with patch('os.replace',fail_second):
            try:install(dest)
            except OSError:pass
            else:raise AssertionError('rollback not tested')
        for name in tools['OLD']:assert (dest/name).read_bytes()==(base/name).read_bytes()
        install(dest)
        for name in tools['OLD']:assert (dest/name).read_bytes()==(root/'plugin'/name).read_bytes()
        install(dest)
        assert len(list(tmp.glob('备份-*')))==2
    print('Installer checks passed')
