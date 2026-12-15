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
# dynamic layout: board grows with the view (update_layout via paint)

setb('sizeidx',1); call('new_game'); setb('curvis',1); setb('cur_r',2); setb('cur_c',4)
mu.mem_write(CS*16+sym['tiles']+5, bytes([b('tiles',5)|0x10]))
calls.clear(); call('paint'); render('/tmp/nb/p7.png')
setb('sizeidx',4); call('new_game'); call('show_solution'); calls.clear(); call('paint'); render('/tmp/nb/p13.png')
setb('sizeidx',0); call('new_game'); calls.clear(); call('paint'); render('/tmp/nb/p5.png')

# dynamic layout: board grows with the view (update_layout via paint)
for view, expect in [((524,338), {5:56,7:40,9:31,11:25,13:21}),
                     ((790,510), {5:90,7:64,9:50,11:41,13:34}),
                     ((1014,678), {5:110,7:88,9:68,11:56,13:47})]:
    globals()['VIEW'] = view
    for si, n in enumerate((5,7,9,11,13)):
        setb('sizeidx', si); call('new_game'); calls.clear(); call('paint')
        assert w('view_w') == view[0] and w('view_h') == view[1], (view, n)
        assert w('cellw') == expect[n], (view, n, w('cellw'))
        assert w('bsize') == expect[n]*n
        assert w('ox') + w('bsize') + 18 == w('panel_x'), (view, n)
        assert w('panel_x') + 190 <= view[0] + 8, (view, n, w('panel_x'))
        assert w('oy') + w('bsize') <= view[1], (view, n)
    print('layout', view, 'ok')
globals()['VIEW'] = (524, 338)
setb('sizeidx',1); call('new_game'); calls.clear(); call('paint')
assert (w('ox'), w('oy'), w('panel_x'), w('panel_y')) == (20, 46, 318, 46)
print('startup layout matches 1.3')
