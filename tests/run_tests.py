# Usage: nasm with [map symbols net.map], then: python3 tests/run_tests.py net.bin net.map
import os; exec(open(os.path.join(os.path.dirname(__file__),'emu.py')).read())
import time
for si in range(5):
    for k in range(20):
        setb('sizeidx', si); call('new_game')
        check_tree()
        assert b('won')==0
        N=b('gsize'); assert w('litcount') < N*N
    print('size', b('gsize'), 'ok, lit', w('litcount'), 'of', w('nn'))
# play: rotate each tile toward solution via cursor
setb('sizeidx',1); call('new_game')
N=b('gsize'); sol=tiles('sol')
for i in range(N*N):
    r,c=divmod(i,N); setb('cur_r',r); setb('cur_c',c)
    for _ in range(4):
        if b('tiles',i)&15==sol[i]: break
        call('rotate_cursor',ax=0)
print('after solving: won',b('won'),'moves',w('moves'),'lit',w('litcount'))
# render a fresh game
setb('sizeidx',1); call('new_game'); setb('curvis',1); setb('cur_r',2); setb('cur_c',4)
mu.mem_write(CS*16+sym['tiles']+5, bytes([b('tiles',5)|0x10]))
calls.clear(); call('paint'); render('/tmp/nb/p7.png')
setb('sizeidx',4); call('new_game'); call('show_solution'); calls.clear(); call('paint'); render('/tmp/nb/p13.png')
setb('sizeidx',0); call('new_game'); calls.clear(); call('paint'); render('/tmp/nb/p5.png')
setb('panel',1); calls.clear(); call('paint'); render('/tmp/nb/info.png'); setb('panel',0)
