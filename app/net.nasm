; SPDX-License-Identifier: Apache-2.0
; Copyright 2026 Johannes Möller, Syhra
; Net for the Ensemble 1.2 / GeoWorks 1.28 profile.
; Language: lang.inc is empty for German (Net) and holds "%define LANG_EN 1"
; for the English edition (NET-Game); build.sh writes it.
; Game idea: "Net" from Simon Tatham's Portable Puzzle Collection.
; This is an independent 8086 implementation; no code was taken over.
;
; Rules: every tile carries pipe ends (right, up, left, down). The tiles were
; scrambled by rotating them. Rotate them back so that every tile is joined
; to the server in the middle. The puzzle is a spanning tree, so the solution
; has no loops and no loose ends.
;
; UNVERIFIED ASSUMPTIONS (not covered by the SDK's ABI inventory):
;  * Right mouse button: GEOS numbers the button messages START_SELECT (195),
;    END_SELECT (196), START_MOVE_COPY (197), END_MOVE_COPY, START_FEATURES
;    (199), END_FEATURES, START_OTHER (201). Only 195/196 are confirmed by the
;    SDK, so 197, 199 and 201 all rotate clockwise. Tested in GeoWorks 1.28:
;    the right button rotates clockwise (build NET2-MAUSTEST).
;  * GeoWorks 1 runs in real mode, so the BIOS tick counter at 0040:006C can
;    be read directly to seed the random generator.
;  * As in Snake, the code resource is writable and stays resident, so the
;    game state lives in CS-relative variables at the end of this file.
; ---------------------------------------------------------------------------
; Lesehilfe (deutsch, ergaenzt): Zwei Empfaenger teilen sich die Datei. Der
; Prozess (G1_METHOD) besitzt nur den Info-Dialog; das Spielfeld ist ein
; eigenes Vis-Objekt mit Methodentabelle vis_class_table (Zeichnen, Expose,
; Tasten, Maus, Menuepunkte Groesse/Neu/Loesung/ Entsperren). VIS_ENTER merkt
; sich bei jedem Vis-Einstieg DS:SI des Objekts in den Prozessdaten
; (V_ODS/V_OSI) und stellt DS auf ES um; vis_ret/vis_super stellen beides vor
; dem Ruecksprung wieder her. Der Spielzustand steht CS-relativ am Dateiende:
; tiles[] traegt je Feld die Leitungsenden als Bits (1 rechts, 2 oben, 4
; links, 8 unten) plus Bit 10h als Sperre, sol[] ist die ungemischte Loesung,
; lit[] markiert die vom Server erreichbaren Felder, queue[] ist die
; Warteschlange der Breitensuche. new_game erzeugt einen Spannbaum (generate),
; kopiert ihn nach sol, mischt durch Drehen (scramble) und rechnet mit
; compute_lit, was schon verbunden ist.
; ---------------------------------------------------------------------------
%include "ensemble12.inc"
%include "lang.inc"
%define PROCESS_CLASS 0x40
%define FONT_TITLE 0x0202           ; Berkeley
%define FONT_UI    0x0A00           ; Bison
%define VIEW_W 524                  ; startup view size (build.sh, project.json);
%define VIEW_H 338                  ; the layout grows with the window, see
                                    ; update_layout (board origin ox/oy and
                                    ; side panel panel_x/panel_y are dynamic)
%define MAXN 13
%define MAXNN MAXN*MAXN
%define DEBUG_MOUSE 0                ; 1 = show the last mouse message number

; Colours (GEOS default palette)
%define C_BLACK  0
%define C_BLUE   1
%define C_GREEN  2
%define C_CYAN   3
%define C_RED    4
%define C_LGREY  7
%define C_DGREY  8
%define C_WHITE  15

; Process data, same layout as the SDK application template / ZGTAB.
%define V_WIN     0xAE
%define V_ODS     0xC0
%define V_OSI     0xC2
%define VIS_CLASS 0x100
; Info dialog (BeispielApp 2.4 / Rechner 1.1): the process draws into the view
%define V_FW   0xC4            ; size of the info view while drawing
%define V_FH   0xC6
%define V_WTAB 0xC8            ; Berkeley width table of the current size
%define V_INFO 0xCA            ; 1 = info dialog open
%define UI_RES   3             ; interface block
%define D_DLG    0xac          ; GenSummons "Info ueber Net" (tools/postbuild.pl)
%define INFO_W   300           ; drawing area of the dialog, see postbuild.pl
%define INFO_H   262
%define FONT_BERK 0x0202       ; Berkeley
%define C_DLG    7             ; dialog grey (Motif)
%define VIS_RES   11
%define VIS_CHUNK 0x22

; VIS_ENTER/FILL: Das Makro sichert die Objektadresse und macht DS zum Segment
; der Prozessdaten, damit [V_WIN] usw. ohne Segment- praefix erreichbar sind;
; Spielvariablen bleiben CS-relativ. FILL ist nur eine Abkuerzung fuer
; fill_rect mit vier Konstanten.
%macro VIS_ENTER 0
 mov [es:V_ODS],ds
 mov [es:V_OSI],si
 push es
 pop ds
%endmacro

%macro FILL 4
 mov ax,%1
 mov bx,%2
 mov cx,%3
 mov dx,%4
 call fill_rect
%endmacro

G1_METHOD 0x0a01, app_open
G1_METHOD 0x0a03, app_close
G1_METHOD 0x0004, meta_attach
G1_METHOD 0x0057, view_closed
G1_METHOD 0x0049, info_exposed
G1_METHOD 0x007b, info_kbd
G1_METHOD 0x0c03, info_menu
G1_METHOD 0x0c04, info_ok
; Methodentabelle des Vis-Objekts: erst die Nachrichtennummern, dann in
; gleicher Reihenfolge die Handler. Die Reihenfolge muss zur Tabelle in
; postbuild.pl passen; die 0Cxxh-Nummern sind die eigenen Menue-Nachrichten
; (Groessen, Neu, Loesung, Entsperren).
vis_class_table:
 db 'G1VISCLS'
 dw 15
 dw 0x2071,0x0049,0x007b,0x00c3,0x00c5,0x00c7,0x00c9
 dw 0x0c10,0x0c11,0x0c12,0x0c13,0x0c14
 dw 0x0c20,0x0c21,0x0c24
 dw vis_draw,vis_exposed,vis_kbd_char,vis_start_select
 dw vis_button_c5,vis_button_c7,vis_button_c9
 dw size_5,size_7,size_9,size_11,size_13
 dw choose_new,choose_solve,choose_unlock

; Prozess oeffnen/schliessen/anhaengen: V_WIN loeschen, damit vor dem ersten
; Zeichnen niemand in ein nicht vorhandenes Fenster malt, sonst alles an die
; Oberklasse weiterreichen.
app_open:
 push es
 pop ds
 mov word [V_WIN],0
 mov di,PROCESS_CLASS
 KCALL 489
 retf

app_close:
 xor cx,cx
 retf

meta_attach:
 mov di,PROCESS_CLASS
 KCALL 489
 retf

; The info view also outputs to the process and reports its closing here.
; While the info dialog is open (V_INFO=1) the message belongs to it and the
; board stays drawable (as in Rechner 1.1).
view_closed:
 cmp word [V_INFO],0
 je .main
 mov word [V_INFO],0
 jmp .super
.main:
 mov word [V_WIN],0
.super:
 mov di,PROCESS_CLASS
 KCALL 489
 retf

; ---------------------------------------------------------------- info dialog
; Spiel > Info ueber Net: a real GenSummons (built in tools/postbuild.pl) with a
; GenView of fixed size (INFO_W x INFO_H). Its output is the process, which
; draws name, version, JME logo and copyright, each line centred by the
; Berkeley widths. Below it "OK"; ESC triggers "OK" (moniker byte 0xFE),
; additionally info_kbd. The board view outputs to the Vis object, so
; MSG 0x0049 and 0x007b reach the process only from the info view.
; Taken over from BeispielApp 2.4 via Rechner 1.1.
; Info-Dialog: V_INFO setzen, bevor der GenSummons geoeffnet wird, damit
; view_closed das Schliessen des Dialogs vom Schliessen des Hauptfensters
; unterscheiden kann. info_ok tut nichts, weil view_closed V_INFO bereits
; zuruecksetzt; ESC in info_kbd schliesst den Dialog ausdruecklich, alle
; anderen Tasten gehen weiter.
info_menu:
 mov word [V_INFO],1
 mov ax,0x4197                    ; MSG_GEN_INTERACTION_INITIATE
 mov si,D_DLG
 call info_ui_call
 retf

info_ok:
 retf                             ; view_closed clears V_INFO

info_kbd:
 test dl,0x81                     ; let releases / state keys pass
 jnz .pass
 cmp cl,0x1b                      ; ESC
 jne .pass
 cmp word [V_INFO],1
 jne .pass
 mov ax,0x419a                    ; MSG_GEN_INTERACTION_DISMISS
 mov si,D_DLG
 call info_ui_call
 retf
.pass:
 mov di,PROCESS_CLASS
 KCALL 489
 retf

; AX message, SI chunk in the interface block
info_ui_call:
 push bx
 push di
 push ax
 mov bx,UI_RES
 KCALL 150                        ; GeodeGetResourceHandle
 pop ax
 mov di,0x80c0
 KCALL 169                        ; ObjMessage (call)
 pop di
 pop bx
 ret

info_exposed:
 mov di,cx
 KCALL 211                        ; GrCreateState
 KCALL 446                        ; GrBeginUpdate
 call info_bounds
 call info_paint
 KCALL 447                        ; GrEndUpdate
 KCALL 212                        ; GrDestroyState
 retf

; DI = gstate: size to V_FW/V_FH, origin to the visible corner
info_bounds:
 push di
 KCALL 440                        ; GrGetWinBounds
 pop di
 push ax
 push bx
 push cx
 push dx
 mov si,ax
 or si,bx
 jz .not
 mov dx,ax
 xor cx,cx
 xor ax,ax
 push di
 KCALL 310                        ; GrApplyTranslation
 pop di
.not:
 pop dx
 pop cx
 pop bx
 pop ax
 sub cx,ax
 sub dx,bx
 inc cx
 inc dx
 mov [V_FW],cx
 mov [V_FH],dx
 ret

; Lines from info_tab: size, y, text (0 = end, size 1 = logo)
; Info-Text aus info_tab abarbeiten: Jeder Eintrag ist Schrift- groesse,
; Y-Position und nullterminierter Text; Groesse 1 ist das Logo (72x72,
; waagerecht zentriert), Groesse 0 das Tabellenende. Nach dem Zeichnen wird SI
; hinter das Nullbyte geschoben, damit der naechste Eintrag gelesen werden
; kann.
info_paint:
 mov al,C_DLG
 push di
 xor ah,ah
 KCALL 355                        ; GrSetAreaColor
 pop di
 xor ax,ax
 xor bx,bx
 mov cx,[V_FW]
 mov dx,[V_FH]
 push di
 KCALL 336                        ; GrFillRect
 pop di
 mov al,0                         ; black
 push di
 xor ah,ah
 KCALL 359                        ; GrSetTextColor
 pop di
 mov si,info_tab
.l:
 mov al,[cs:si]
 or al,al
 jz .d
 mov bx,[cs:si+1]
 add si,3
 cmp al,1
 je .logo
 xor ah,ah
 push si
 push bx
 call info_font
 pop bx
 pop si
 call info_center
.skip:
 mov al,[cs:si]                   ; behind the NUL
 inc si
 or al,al
 jnz .skip
 jmp .l
.logo:
 push si
 mov ax,[V_FW]
 sub ax,72
 sar ax,1
 push di
 push ds
 push cs
 pop ds
 mov si,logo_bmp
 xor dx,dx                        ; no callback
 xor cx,cx
 KCALL 326                        ; GrDrawBitmap
 pop ds
 pop di
 pop si
 jmp .l
.d:
 ret

; AX = point size (10 or 12), plain style
info_font:
 push di
 mov bx,bw10
 cmp ax,12
 jb .t
 mov bx,bw12
.t:
 mov [V_WTAB],bx
 mov dx,ax
 mov cx,FONT_BERK
 xor ah,ah
 KCALL 366                        ; GrSetFont
 pop di
 push di
 xor al,al
 mov ah,0xff
 KCALL 362                        ; GrSetTextStyle: all styles off
 pop di
 ret

; CS:SI NUL text centred horizontally in line BX
info_center:
 push bx
 xor dx,dx                        ; width in pixels
 push si
.w:
 mov al,[cs:si]
 or al,al
 jz .e
 inc si
 sub al,0x20
 jb .w
 xor ah,ah
 mov bx,ax
 add bx,[V_WTAB]
 mov al,[cs:bx]
 add dx,ax
 jmp .w
.e:
 pop si
 pop bx
 mov ax,[V_FW]
 sub ax,dx
 sar ax,1
 jns .x
 xor ax,ax
.x:
 push di
 push si
 push ds
 push cs
 pop ds
 xor cx,cx
 KCALL 330                        ; GrDrawText
 pop ds
 pop si
 pop di
 ret

; size, y, text  (GEOS charset: 0x9A o-umlaut, 0x9F u-umlaut, 0xA9 copyright,
; 0xE3/0xD2 German quotes)
info_tab:
%ifdef LANG_EN
 db 12
 dw 6
 db 'NET-Game',0
%else
 db 12
 dw 6
 db 'Net',0
%endif
 db 12
 dw 24
 db 'Version 1.4',0
 db 1                             ; logo 72x72, no text
 dw 46
%ifdef LANG_EN
 db 10
 dw 126
 db 'Puzzle game after "Net" from',0
 db 10
 dw 140
 db "Simon Tatham's Portable Puzzle Collection",0
 db 10
 dw 154
 db 'Own implementation in 8086 assembler',0
 db 10
 dw 168
 db 'for GeoWorks 1.*',0
%else
 db 10
 dw 126
 db 'Denkspiel nach ',0xE3,'Net',0xD2,' aus',0
 db 10
 dw 140
 db "Simon Tatham's Portable Puzzle Collection",0
 db 10
 dw 154
 db 'Eigene Umsetzung in 8086-Assembler',0
 db 10
 dw 168
 db 'f',0x9F,'r GeoWorks 1.*',0
%endif
 db 12
 dw 190
 db '2026 ',0xA9,' by M',0x9A,'llerjaner',0
 db 12
 dw 208
 db 'Johannes M',0x9A,'ller, Syhra',0
%ifdef LANG_EN
 db 10
 dw 228
 db 'Apache License 2.0',0
%else
 db 10
 dw 228
 db 'Apache-Lizenz 2.0',0
%endif
 db 10
 dw 242
 db 'Build: 20261215-NET5',0
 db 0

; ---------------------------------------------------------------- menus
; Menuepunkte: Die Groessen-Einstiege setzen nur sizeidx und fallen in
; size_changed/choose_new_body durch; Neu, Loesung zeigen und Entsperren rufen
; ihre Spielfunktion und zeichnen danach neu. VIS_ENTER steht an jedem
; Einstieg, weil Menue-Nachrichten direkt ans Vis-Objekt gehen und DS:SI erst
; gesichert werden muss.
size_5:
 VIS_ENTER
 mov byte [cs:sizeidx],0
 jmp size_changed
size_7:
 VIS_ENTER
 mov byte [cs:sizeidx],1
 jmp size_changed
size_9:
 VIS_ENTER
 mov byte [cs:sizeidx],2
 jmp size_changed
size_11:
 VIS_ENTER
 mov byte [cs:sizeidx],3
 jmp size_changed
size_13:
 VIS_ENTER
 mov byte [cs:sizeidx],4
size_changed:
choose_new_body:
 call new_game
 call redraw
 jmp vis_ret

choose_new:
 VIS_ENTER
 jmp choose_new_body

choose_solve:
 VIS_ENTER
 call show_solution
 call redraw
 jmp vis_ret

choose_unlock:
 VIS_ENTER
 call unlock_all
 call redraw
 jmp vis_ret

; ---------------------------------------------------------------- vis
; Zeichnen: V_WIN=1 bedeutet "Fenster existiert", redraw darf also malen. Beim
; allerersten Zeichnen wird erst ein Spiel erzeugt (inited), DI (GState) liegt
; solange auf dem Stapel, weil new_game Register veraendert. vis_exposed malt
; selbst nichts, sondern gibt die Nachricht an die Oberklasse weiter, die dann
; MSG_VIS_DRAW ausloest.
vis_draw:
 VIS_ENTER
 mov word [V_WIN],1
 mov di,bp
 cmp byte [cs:inited],0
 jne .paint
 push di
 call new_game
 pop di
.paint:
 call paint
 jmp vis_ret

vis_exposed:
 VIS_ENTER
 mov word [V_WIN],1
 mov ax,0x0049
 jmp vis_super

vis_ret:
 mov si,[V_OSI]
 mov ds,[V_ODS]
 retf

vis_super:
 push ds
 pop es
 mov si,[V_OSI]
 mov ds,[V_ODS]
 mov di,VIS_CLASS
 KCALL 489
 retf

; Tasten: Loslassen/Statustasten ignorieren. Pfeiltasten (CH=0FFh,
; CL=90h..93h) bewegen den roten Cursor, aber nur wenn er schon sichtbar ist;
; der erste Pfeildruck macht ihn nur sichtbar (.show), damit er nicht von
; einer unsichtbaren Position aus springt. Leertaste/Eingabe/D drehen rechts,
; A links, L sperrt, N ist neu. Behandelte Tasten melden 8000h (verarbeitet),
; der Rest geht an die Oberklasse. An den Feldraendern bleibt der Cursor
; stehen.
vis_kbd_char:
 VIS_ENTER
 test dl,0x81                    ; ignore key releases (see Snake)
 jnz .pass
 cmp ch,0xff
 jne .ascii
 cmp cl,0x90
 je .up
 cmp cl,0x91
 je .down
 cmp cl,0x92
 je .right
 cmp cl,0x93
 je .left
 jmp .pass
.ascii:
 mov al,cl
 cmp al,' '
 je .cw
 cmp al,13
 je .cw
 or al,0x20
 cmp al,'d'
 je .cw
 cmp al,'a'
 je .ccw
 cmp al,'l'
 je .lock
 cmp al,'n'
 je .new
 jmp .pass
.up:
 cmp byte [cs:curvis],0
 je .show
 cmp byte [cs:cur_r],0
 je .show
 dec byte [cs:cur_r]
 jmp .show
.down:
 cmp byte [cs:curvis],0
 je .show
 mov al,[cs:cur_r]
 inc al
 cmp al,[cs:gsize]
 jae .show
 mov [cs:cur_r],al
 jmp .show
.left:
 cmp byte [cs:curvis],0
 je .show
 cmp byte [cs:cur_c],0
 je .show
 dec byte [cs:cur_c]
 jmp .show
.right:
 cmp byte [cs:curvis],0
 je .show
 mov al,[cs:cur_c]
 inc al
 cmp al,[cs:gsize]
 jae .show
 mov [cs:cur_c],al
.show:
 mov byte [cs:curvis],1
 jmp .redraw
.cw:
 mov byte [cs:curvis],1
 mov al,0
 call rotate_cursor
 jmp .redraw
.ccw:
 mov byte [cs:curvis],1
 mov al,1
 call rotate_cursor
 jmp .redraw
.lock:
 mov byte [cs:curvis],1
 call toggle_lock
 jmp .redraw
.new:
 call new_game
.redraw:
 call redraw
 mov ax,0x8000
 jmp vis_ret
.pass:
 mov ax,0x007b
 jmp vis_super

; Left button rotates anticlockwise, right button clockwise (as in Net).
; Maus: Linke Taste dreht links, die drei anderen Tasten- Nachrichten
; (c5/c7/c9, siehe Kopf-Kommentar) gelten als rechte Taste und drehen rechts;
; mdir merkt die Richtung, lastmsg nur fuer die DEBUG_MOUSE-Anzeige.
; mouse_common rechnet die Fenster- koordinate in Reihe/Spalte um (Ursprung
; abziehen, durch cellw teilen) und verwirft Klicks ausserhalb des Feldes; der
; Tastatur- Cursor wird versteckt, weil jetzt die Maus das Feld bestimmt.
vis_start_select:
 VIS_ENTER
 mov byte [cs:mdir],1
 mov word [cs:lastmsg],0x00c3
 jmp mouse_common
vis_button_c5:
 VIS_ENTER
 mov word [cs:lastmsg],0x00c5
 jmp mouse_right
vis_button_c7:
 VIS_ENTER
 mov word [cs:lastmsg],0x00c7
 jmp mouse_right
vis_button_c9:
 VIS_ENTER
 mov word [cs:lastmsg],0x00c9
mouse_right:
 mov byte [cs:mdir],0
mouse_common:
 sub cx,[cs:ox]
 jl .done
 sub dx,[cs:oy]
 jl .done
 mov bx,[cs:cellw]
 mov ax,dx
 xor dx,dx
 div bx                          ; AX = row
 cmp al,[cs:gsize]
 jae .done
 or ah,ah
 jnz .done
 mov [cs:tmp_r],al
 mov ax,cx
 xor dx,dx
 div bx                          ; AX = column
 cmp al,[cs:gsize]
 jae .done
 or ah,ah
 jnz .done
 mov [cs:cur_c],al
 mov al,[cs:tmp_r]
 mov [cs:cur_r],al
 mov byte [cs:curvis],0
 mov al,[cs:mdir]
 call rotate_cursor
.redraw:
 call redraw
.done:
 mov ax,0x8000
 jmp vis_ret

; Neu zeichnen ausserhalb von MSG_VIS_DRAW: Erst einen GState auf die Sicht
; holen (begin_direct), dann MSG_VIS_DRAW ans eigene Objekt schicken, damit
; GEOS die Clipping-Region selbst setzt und paint nicht ueber verdeckte
; Fensterteile malt. V_ODS/V_OSI werden gerettet, weil der verschachtelte
; Aufruf VIS_ENTER erneut ausfuehrt und sie sonst ueberschreiben wuerde.
redraw:
 cmp word [V_WIN],0
 je .done
 push word [V_ODS]
 push word [V_OSI]
 call begin_direct
 jc .restore
 ; Draw through MSG_VIS_DRAW, like ZGTAB, so GEOS keeps the clipping.
 push di
 push bp
 mov bp,di
 mov bx,VIS_RES
 KCALL 150
 mov si,VIS_CHUNK
 mov ax,0x2071
 xor cx,cx
 mov di,0x8080
 KCALL 169
 pop bp
 pop di
 KCALL 212
.restore:
 pop word [V_OSI]
 pop word [V_ODS]
.done:
 ret

begin_direct:
 push si
 push bp
 mov bx,VIS_RES
 KCALL 150
 mov si,VIS_CHUNK
 mov ax,0x2063
 mov di,0x8080
 KCALL 169
 mov di,bp
 pop bp
 pop si
 or di,di
 jz .no
 clc
 ret
.no:
 stc
 ret

; ---------------------------------------------------------------- game
; Random numbers: 16-bit xorshift (7, 9, 8). Returns AX; destroys CL, DX.
rand:
 mov ax,[cs:seed]
 mov dx,ax
 mov cl,7
 shl dx,cl
 xor ax,dx
 mov dx,ax
 mov cl,9
 shr dx,cl
 xor ax,dx
 mov dx,ax
 mov cl,8
 shl dx,cl
 xor ax,dx
 mov [cs:seed],ax
 ret

; Aus sizeidx alle Masse holen: Feldgroesse, Zellbreite, Leitungs- dicke,
; Endpunkt- und Serverkasten aus den tab_*-Tabellen (die Werte dort sind
; Gestaltungswerte fuer die Startfenstergroesse; update_layout skaliert sie
; spaeter mit). Cursor und Server kommen in die Mitte: center = Mitte*gsize +
; Mitte, weil die Groessen alle ungerade sind und es eine echte Mitte gibt.
set_geometry:
 xor bh,bh
 mov bl,[cs:sizeidx]
 mov al,[cs:tab_size+bx]
 mov [cs:gsize],al
 mov al,[cs:tab_cell+bx]
 xor ah,ah
 mov [cs:cellw],ax
 mov dl,[cs:gsize]
 mul dl
 mov [cs:bsize],ax
 mov al,[cs:tab_thick+bx]
 xor ah,ah
 mov [cs:thick],ax
 mov al,[cs:tab_ebox+bx]
 mov [cs:ebox],ax
 mov al,[cs:tab_sbox+bx]
 mov [cs:sbox],ax
 mov al,[cs:gsize]
 mul al
 mov [cs:nn],ax
 mov al,[cs:gsize]
 shr al,1
 mov [cs:cur_r],al
 mov [cs:cur_c],al
 mul byte [cs:gsize]
 mov bl,[cs:gsize]
 shr bl,1
 xor bh,bh
 add ax,bx
 mov [cs:center],ax
 ret

; Neues Spiel: Zufallskeim aus dem BIOS-Tickzaehler (0040:006C) mit dem alten
; Keim verknuepfen und um eine Konstante verschieben, damit auch zwei schnelle
; Neustarts verschieden mischen; 0 wird ersetzt, weil xorshift mit 0 fuer
; immer 0 liefern wuerde. Dann Spannbaum erzeugen, als Loesung kopieren,
; mischen und so lange erneut mischen, bis das Feld nicht schon geloest
; daliegt.
new_game:
 push di
 push es
 mov ax,0x40
 mov es,ax
 mov ax,[es:0x6c]                ; BIOS tick counter
 pop es
 xor [cs:seed],ax
 add word [cs:seed],0x6d2b
 cmp word [cs:seed],0
 jne .seeded
 mov word [cs:seed],0x1234
.seeded:
 call set_geometry
 call generate
 xor bx,bx
.copy:
 mov al,[cs:tiles+bx]
 mov [cs:sol+bx],al
 inc bx
 cmp bx,[cs:nn]
 jb .copy
.scramble:
 call scramble
 call compute_lit
 cmp byte [cs:won],0
 jne .scramble
 mov word [cs:moves],0
 mov byte [cs:shown],0
 mov byte [cs:curvis],0
 mov byte [cs:inited],1
 pop di
 ret

; idx in AX -> crow, ccol
idx_rowcol:
 div byte [cs:gsize]
 mov [cs:crow],al
 mov [cs:ccol],ah
 ret

; Neighbour of cidx (crow/ccol) in direction cdir (0 R, 1 U, 2 L, 3 D).
; Returns BX = neighbour index, CF = 1 at the board edge.
neighbor:
 mov bx,[cs:cidx]
 mov al,[cs:cdir]
 mov ah,[cs:gsize]
 dec ah
 cmp al,0
 jne .up
 cmp [cs:ccol],ah
 jae .none
 inc bx
 clc
 ret
.up:
 cmp al,1
 jne .left
 cmp byte [cs:crow],0
 je .none
 mov al,[cs:gsize]
 xor ah,ah
 sub bx,ax
 clc
 ret
.left:
 cmp al,2
 jne .down
 cmp byte [cs:ccol],0
 je .none
 dec bx
 clc
 ret
.down:
 cmp [cs:crow],ah
 jae .none
 mov al,[cs:gsize]
 xor ah,ah
 add bx,ax
 clc
 ret
.none:
 stc
 ret

; AL = 1 << cdir, AH = 1 << opposite direction
dir_bits:
 mov cl,[cs:cdir]
 mov al,1
 shl al,cl
 add cl,2
 and cl,3
 mov ah,1
 shl ah,cl
 ret

; Random spanning tree grown from the server. No tile gets four ends.
; Spannbaum wachsen lassen: lit[] bedeutet hier "schon im Baum", queue[] haelt
; alle Baumfelder. Jeder Versuch waehlt ein zufaelliges Baumfeld und eine
; zufaellige Richtung; verworfen wird, wenn das Feld schon drei Enden hat
; (kein Vierfach-Kreuz), der Nachbar ausserhalb liegt oder schon im Baum ist.
; Sonst bekommt das Feld sein Leitungsbit und der Nachbar das Gegenbit, und
; der Nachbar wird Teil des Baums. So entsteht genau ein Weg zwischen je zwei
; Feldern, also eine eindeutige Loesung ohne Schleifen. Nach 40000
; Fehlversuchen (Sicherheitsgrenze, Erfahrungswert) Neustart.
generate:
.restart:
 xor bx,bx
.clear:
 mov byte [cs:tiles+bx],0
 mov byte [cs:lit+bx],0
 inc bx
 cmp bx,MAXNN
 jb .clear
 mov bx,[cs:center]
 mov byte [cs:lit+bx],1          ; lit[] = "in tree" while generating
 mov [cs:queue],bl
 mov word [cs:qtail],1
 mov word [cs:iter],0
.loop:
 mov ax,[cs:qtail]
 cmp ax,[cs:nn]
 jae .done
 inc word [cs:iter]
 cmp word [cs:iter],40000
 jae .restart
 call rand
 xor dx,dx
 div word [cs:qtail]
 mov si,dx
 xor ax,ax
 mov al,[cs:queue+si]
 mov [cs:cidx],ax
 call idx_rowcol
 mov bx,[cs:cidx]
 mov al,[cs:tiles+bx]
 xor ah,ah
 mov si,ax
 cmp byte [cs:popcnt+si],3
 jae .loop
 call rand
 mov al,ah
 and al,3
 mov [cs:cdir],al
 call neighbor
 jc .loop
 cmp byte [cs:lit+bx],0
 jne .loop
 mov byte [cs:lit+bx],1
 mov si,[cs:qtail]
 mov [cs:queue+si],bl
 inc word [cs:qtail]
 call dir_bits
 or [cs:tiles+bx],ah
 mov bx,[cs:cidx]
 or [cs:tiles+bx],al
 jmp .loop
.done:
 ret

; Mischen: Jedes Feld wird 0 bis 3 mal rechts gedreht (Zufalls- hochbyte und
; 3). Gedreht wird ueber die rotcw-Tabelle, die fuer jede der 16
; Bitkombinationen das Ergebnis enthaelt; das Sperrbit 10h kann hier noch
; nicht gesetzt sein und geht durch AND 0Fh weg.
scramble:
 xor bx,bx
.tile:
 push bx
 call rand
 pop bx
 mov dl,ah
 and dl,3
.rot:
 or dl,dl
 jz .next
 mov al,[cs:tiles+bx]
 and al,0x0f
 push bx
 mov bl,al
 xor bh,bh
 mov al,[cs:rotcw+bx]
 pop bx
 mov [cs:tiles+bx],al
 dec dl
 jmp .rot
.next:
 inc bx
 cmp bx,[cs:nn]
 jb .tile
 ret

; Flood fill from the server along matching pipe ends.
; Verbundene Felder per Breitensuche ab Server: Ein Nachbar zaehlt nur, wenn
; das eigene Feld ein Ende zu ihm hat UND er das Gegen- ende zurueck hat;
; einseitige Enden sind Sackgassen. lit[] verhindert Doppelbesuche, queue[]
; ist die Arbeitsliste mit Kopf- und Endzeiger. Am Ende ist litcount die Zahl
; erreichter Felder und won genau dann 1, wenn alle Felder erreicht wurden.
compute_lit:
 xor bx,bx
.clear:
 mov byte [cs:lit+bx],0
 inc bx
 cmp bx,MAXNN
 jb .clear
 mov bx,[cs:center]
 mov byte [cs:lit+bx],1
 mov [cs:queue],bl
 mov word [cs:qhead],0
 mov word [cs:qtail],1
.loop:
 mov si,[cs:qhead]
 cmp si,[cs:qtail]
 jae .end
 inc word [cs:qhead]
 xor ax,ax
 mov al,[cs:queue+si]
 mov [cs:cidx],ax
 call idx_rowcol
 mov bx,[cs:cidx]
 mov al,[cs:tiles+bx]
 mov [cs:ctile],al
 mov byte [cs:cdir],0
.dir:
 call dir_bits
 test [cs:ctile],al
 jz .next
 push ax
 call neighbor
 pop ax
 jc .next
 test [cs:tiles+bx],ah
 jz .next
 cmp byte [cs:lit+bx],0
 jne .next
 mov byte [cs:lit+bx],1
 mov si,[cs:qtail]
 mov [cs:queue+si],bl
 inc word [cs:qtail]
.next:
 inc byte [cs:cdir]
 cmp byte [cs:cdir],4
 jb .dir
 jmp .loop
.end:
 mov ax,[cs:qtail]
 mov [cs:litcount],ax
 mov byte [cs:won],0
 cmp ax,[cs:nn]
 jne .ret
 mov byte [cs:won],1
.ret:
 ret

cursor_index:
 mov al,[cs:cur_r]
 mul byte [cs:gsize]
 add al,[cs:cur_c]
 adc ah,0
 mov bx,ax
 ret

; AL = 0 clockwise, 1 anticlockwise
; Feld unter dem Cursor drehen: Nach Gewinn oder gezeigter Loesung ist Drehen
; gesperrt, ebenso bei gesetztem Sperrbit 10h. Das Sperrbit wird vor dem
; Drehen abgetrennt (DH) und danach wieder angeklebt, weil rotcw/rotccw nur
; die unteren vier Bits kennen. Jeder erfolgreiche Drehzug zaehlt als Zug und
; loest compute_lit aus.
rotate_cursor:
 cmp byte [cs:won],0
 jne .no
 cmp byte [cs:shown],0
 jne .no
 push ax
 call cursor_index
 pop ax
 mov ah,[cs:tiles+bx]
 test ah,0x10
 jnz .no
 mov dh,ah
 and dh,0xf0
 and ah,0x0f
 push bx
 mov bl,ah
 xor bh,bh
 or al,al
 jnz .ccw
 mov ah,[cs:rotcw+bx]
 jmp .set
.ccw:
 mov ah,[cs:rotccw+bx]
.set:
 pop bx
 or ah,dh
 mov [cs:tiles+bx],ah
 inc word [cs:moves]
 call compute_lit
.no:
 ret

; Sperre umschalten bzw. alle Sperren loesen: Sperren ist nur ein Merker des
; Spielers ("dieses Feld stimmt schon"), es aendert weder Leitungen noch
; Verbindung; deshalb kein compute_lit noetig. show_solution kopiert sol[]
; ueber tiles[] (Sperren fallen dabei weg), rechnet die Verbindung neu und
; sperrt weiteres Drehen.
toggle_lock:
 cmp byte [cs:won],0
 jne .no
 cmp byte [cs:shown],0
 jne .no
 call cursor_index
 xor byte [cs:tiles+bx],0x10
.no:
 ret

unlock_all:
 xor bx,bx
.l:
 and byte [cs:tiles+bx],0x0f
 inc bx
 cmp bx,MAXNN
 jb .l
 ret

show_solution:
 xor bx,bx
.l:
 mov al,[cs:sol+bx]
 mov [cs:tiles+bx],al
 inc bx
 cmp bx,MAXNN
 jb .l
 call compute_lit
 mov byte [cs:shown],1
 mov byte [cs:curvis],0
 ret

; ---------------------------------------------------------------- drawing
; AX/BX = point, CS:SI = bytes, CX = byte count. GState remains in DI.
draw_text:
 push ds
 push cs
 pop ds
 push di
 KCALL 330                       ; GrDrawText
 pop di
 pop ds
 ret

set_area:
 push di
 KCALL 355                       ; GrSetAreaColor
 pop di
 ret

set_text_color:
 push di
 KCALL 359                       ; GrSetTextColor
 pop di
 ret

set_font:
 push di
 KCALL 366                       ; GrSetFont
 pop di
 ret

fill_rect:
 push di
 KCALL 336                       ; GrFillRect
 pop di
 ret

ui_font:
 mov cx,FONT_UI
 mov dx,10
 mov ax,10
 jmp set_font

big_font:
 mov cx,FONT_TITLE
 mov dx,18
 mov ax,18
 jmp set_font

; Recompute the layout from the actual view size, so the board grows when
; the window is enlarged or maximized (as in Uki/Tetris). DI = gstate.
; At the startup size 524x338 this reproduces the fixed layout of 1.3:
; board at 20,46, side panel at 318,46, cell from tab_cell.
update_layout:
 push di
 KCALL 440                        ; GrGetWinBounds: AX,BX,CX,DX
 pop di
 sub cx,ax
 inc cx                           ; CX = view width
 sub dx,bx
 inc dx                           ; DX = view height
 cmp cx,300
 jb .def
 cmp cx,2048
 ja .def
 cmp dx,240
 jb .def
 cmp dx,1536
 jbe .ok
.def:
 mov cx,VIEW_W
 mov dx,VIEW_H
.ok:
 mov [cs:view_w],cx
 mov [cs:view_h],dx
 mov ax,dx
 sub ax,58                        ; title area + bottom margin
 mov [cs:avail_h],ax
 mov ax,cx
 sub ax,236                       ; margins + side panel (190) + gap (18)
 cmp ax,[cs:avail_h]
 jbe .min
 mov ax,[cs:avail_h]
.min:                             ; AX = largest square board that fits
 xor dx,dx
 xor bh,bh
 mov bl,[cs:gsize]
 div bx                           ; AX = cell size
 cmp ax,110
 jbe .cap
 mov ax,110
.cap:
 cmp ax,12
 jae .floor
 mov ax,12
.floor:
 mov [cs:cellw],ax
 mul byte [cs:gsize]
 mov [cs:bsize],ax
 ; horizontal: fixed at startup size, centred group when wider
 cmp word [cs:view_w],560
 ja .centre
 mov word [cs:ox],20
 mov ax,[cs:bsize]
 add ax,38                        ; ox + board + gap
 mov [cs:panel_x],ax
 jmp .vert
.centre:
 mov ax,[cs:bsize]
 add ax,208                       ; board + gap + panel
 mov bx,[cs:view_w]
 sub bx,ax
 jns .ox
 xor bx,bx
.ox:
 shr bx,1
 cmp bx,20
 jae .ox2
 mov bx,20
.ox2:
 mov [cs:ox],bx
 add bx,[cs:bsize]
 add bx,18
 mov [cs:panel_x],bx
.vert:
 cmp word [cs:view_h],400
 ja .vcentre
 mov word [cs:oy],46
 mov word [cs:panel_y],46
 mov word [cs:hint_off],84        ; compact panel, no clipped hint lines
 mov word [cs:hint_dy],13
 jmp .scale
.vcentre:
 mov ax,[cs:avail_h]
 sub ax,[cs:bsize]
 jns .oy
 xor ax,ax
.oy:
 shr ax,1
 add ax,46
 mov [cs:oy],ax
 mov ax,[cs:bsize]
 sub ax,280
 jns .py
 xor ax,ax
.py:
 shr ax,1
 add ax,[cs:oy]
 mov [cs:panel_y],ax
 mov word [cs:hint_off],110
 mov word [cs:hint_dy],16
.scale:
 ; pipe thickness and box sizes grow with the cell, never below the
 ; values of the fixed layout (tab_thick/tab_ebox/tab_sbox)
 xor bh,bh
 mov bl,[cs:sizeidx]
 mov al,[cs:tab_thick+bx]
 xor ah,ah
 mov [cs:thick],ax
 mov al,[cs:tab_ebox+bx]
 xor ah,ah
 mov [cs:ebox],ax
 mov al,[cs:tab_sbox+bx]
 xor ah,ah
 mov [cs:sbox],ax
 mov ax,[cs:cellw]
 mov cx,3
 mul cx
 mov cx,20
 div cx                           ; thick = cell*3/20
 cmp ax,[cs:thick]
 jbe .t
 mov [cs:thick],ax
.t:
 mov ax,[cs:cellw]
 add ax,ax
 mov cx,5
 xor dx,dx
 div cx                           ; ebox = cell*2/5
 cmp ax,[cs:ebox]
 jbe .e
 mov [cs:ebox],ax
.e:
 mov ax,[cs:cellw]
 shr ax,1                         ; sbox = cell/2
 cmp ax,[cs:sbox]
 jbe .s
 mov [cs:sbox],ax
.s:
 ret

; Gesamtbild: Erst Layout an die wirkliche Fenstergroesse anpassen, dann
; weisser Grund, Titel, dunkelgrauer Rahmen (er scheint als Gitterlinie
; zwischen den um ein Pixel eingerueckten Feldern durch), jedes Feld einzeln
; und zum Schluss die Seitenleiste.
paint:
 call update_layout
 mov ax,C_WHITE
 call set_area
 xor ax,ax
 xor bx,bx
 mov cx,[cs:view_w]
 mov dx,[cs:view_h]
 call fill_rect
 mov ax,C_BLACK
 call set_text_color
 call big_font
 mov ax,[cs:ox]
 mov bx,12
 mov si,title
 mov cx,title_end-title
 call draw_text
 ; board background = grid lines
 mov ax,C_DGREY
 call set_area
 mov cx,[cs:bsize]
 add cx,[cs:ox]
 add cx,2
 mov dx,[cs:bsize]
 add dx,[cs:oy]
 add dx,2
 mov ax,[cs:ox]
 sub ax,2
 mov bx,[cs:oy]
 sub bx,2
 call fill_rect
 mov word [cs:pidx],0
.cell:
 mov ax,[cs:pidx]
 cmp ax,[cs:nn]
 jae .cells_done
 call draw_cell
 inc word [cs:pidx]
 jmp .cell
.cells_done:
 jmp paint_panel

; Draw tile pidx.
; Ein Feld malen: Aus dem Index Reihe/Spalte und daraus die Pixelgrenzen
; x0/x1/y0/y1 sowie den Leitungsstreifen px0..px1/ py0..py1 in der Feldmitte
; ableiten. Hintergrund weiss, bei Sperre hellgrau; Leitungen schwarz,
; verbunden (clit) tuerkis. Jedes gesetzte Bit malt einen Streifen von der
; Mitte zur Feldkante. Server (Mitte, blauer Kasten) und Endpunkte mit genau
; einem Ende (popcnt=1, Kasten in Leitungsfarbe) bekommen einen Kasten mit
; schwarzem Rand; der rote Cursorrahmen kommt zuletzt obendrauf.
draw_cell:
 mov bx,ax
 mov al,[cs:tiles+bx]
 mov [cs:ctile],al
 mov al,[cs:lit+bx]
 mov [cs:clit],al
 mov ax,bx
 call idx_rowcol
 mov al,[cs:ccol]
 mul byte [cs:cellw]
 add ax,[cs:ox]
 mov [cs:x0],ax
 add ax,[cs:cellw]
 mov [cs:x1],ax
 mov al,[cs:crow]
 mul byte [cs:cellw]
 add ax,[cs:oy]
 mov [cs:y0],ax
 add ax,[cs:cellw]
 mov [cs:y1],ax
 mov ax,[cs:cellw]
 sub ax,[cs:thick]
 shr ax,1
 mov bx,ax
 add ax,[cs:x0]
 mov [cs:px0],ax
 add ax,[cs:thick]
 mov [cs:px1],ax
 mov ax,bx
 add ax,[cs:y0]
 mov [cs:py0],ax
 add ax,[cs:thick]
 mov [cs:py1],ax
 ; tile background: light grey when locked
 mov ax,C_WHITE
 test byte [cs:ctile],0x10
 jz .bg
 mov ax,C_LGREY
.bg:
 call set_area
 mov ax,[cs:x0]
 inc ax
 mov bx,[cs:y0]
 inc bx
 mov cx,[cs:x1]
 dec cx
 mov dx,[cs:y1]
 dec dx
 call fill_rect
 ; pipes
 mov ax,C_BLACK
 cmp byte [cs:clit],0
 je .pc
 mov ax,C_CYAN
.pc:
 call set_area
 test byte [cs:ctile],1
 jz .no_r
 mov ax,[cs:px0]
 mov bx,[cs:py0]
 mov cx,[cs:x1]
 mov dx,[cs:py1]
 call fill_rect
.no_r:
 test byte [cs:ctile],2
 jz .no_u
 mov ax,[cs:px0]
 mov bx,[cs:y0]
 mov cx,[cs:px1]
 mov dx,[cs:py1]
 call fill_rect
.no_u:
 test byte [cs:ctile],4
 jz .no_l
 mov ax,[cs:x0]
 mov bx,[cs:py0]
 mov cx,[cs:px1]
 mov dx,[cs:py1]
 call fill_rect
.no_l:
 test byte [cs:ctile],8
 jz .no_d
 mov ax,[cs:px0]
 mov bx,[cs:py0]
 mov cx,[cs:px1]
 mov dx,[cs:y1]
 call fill_rect
.no_d:
 ; server in the middle, computers at the dead ends
 mov ax,[cs:pidx]
 cmp ax,[cs:center]
 jne .endpoint
 mov ax,[cs:sbox]
 mov byte [cs:boxcol],C_BLUE
 jmp .box
.endpoint:
 mov al,[cs:ctile]
 and al,0x0f
 xor ah,ah
 mov si,ax
 cmp byte [cs:popcnt+si],1
 jne .cursor
 mov byte [cs:boxcol],C_WHITE
 cmp byte [cs:clit],0
 je .ecol
 mov byte [cs:boxcol],C_CYAN
.ecol:
 mov ax,[cs:ebox]
.box:
 mov [cs:bsz],ax
 mov bx,[cs:cellw]
 sub bx,ax
 shr bx,1
 mov ax,bx
 add ax,[cs:x0]
 mov [cs:bx0],ax
 add bx,[cs:y0]
 mov [cs:by0],bx
 mov ax,C_BLACK
 call set_area
 mov ax,[cs:bx0]
 mov bx,[cs:by0]
 mov cx,ax
 add cx,[cs:bsz]
 mov dx,bx
 add dx,[cs:bsz]
 call fill_rect
 mov al,[cs:boxcol]
 xor ah,ah
 call set_area
 mov ax,[cs:bx0]
 add ax,2
 mov bx,[cs:by0]
 add bx,2
 mov cx,[cs:bx0]
 add cx,[cs:bsz]
 sub cx,2
 mov dx,[cs:by0]
 add dx,[cs:bsz]
 sub dx,2
 call fill_rect
.cursor:
 cmp byte [cs:curvis],0
 je .done
 call cursor_index
 cmp bx,[cs:pidx]
 jne .done
 mov ax,C_RED
 call set_area
 mov ax,[cs:x0]
 inc ax
 mov bx,[cs:y0]
 inc bx
 mov cx,[cs:x1]
 dec cx
 mov dx,bx
 add dx,2
 call fill_rect                  ; top
 mov ax,[cs:x0]
 inc ax
 mov dx,[cs:y1]
 dec dx
 mov bx,dx
 sub bx,2
 mov cx,[cs:x1]
 dec cx
 call fill_rect                  ; bottom
 mov ax,[cs:x0]
 inc ax
 mov cx,ax
 add cx,2
 mov bx,[cs:y0]
 inc bx
 mov dx,[cs:y1]
 dec dx
 call fill_rect                  ; left
 mov cx,[cs:x1]
 dec cx
 mov ax,cx
 sub ax,2
 mov bx,[cs:y0]
 inc bx
 mov dx,[cs:y1]
 dec dx
 call fill_rect                  ; right
.done:
 ret

; ---- text buffer helpers
buf_reset:
 mov word [cs:blen],0
 ret

; CS:SI = text, CX = length
buf_str:
 jcxz .done
 mov al,[cs:si]
 mov bx,[cs:blen]
 mov [cs:buf+bx],al
 inc word [cs:blen]
 inc si
 dec cx
 jmp buf_str
.done:
 ret

; AX = unsigned number
buf_num:
 xor cx,cx
 mov bx,10
.div:
 xor dx,dx
 div bx
 push dx
 inc cx
 or ax,ax
 jnz .div
.out:
 pop ax
 add al,'0'
 mov bx,[cs:blen]
 mov [cs:buf+bx],al
 inc word [cs:blen]
 loop .out
 ret

; AX/BX = point
buf_draw:
 mov si,buf
 mov cx,[cs:blen]
 jmp draw_text

; Seitenleiste: Groesse, Zuege und Verbunden-Zahl als Pufferzeilen, darunter
; gross der Status (geloest gruen, Loesung gezeigt rot) und die Hilfezeilen
; aus der LINE-Liste (Laengenbyte vor jedem Text, 0 beendet). hint_off/hint_dy
; kommen aus update_layout, damit die Hinweise bei kleinem Fenster enger
; stehen.
paint_panel:
 mov ax,C_BLACK
 call set_text_color
 call ui_font
 ; Größe: 7 x 7
 call buf_reset
 mov si,s_size
 mov cx,s_size_end-s_size
 call buf_str
 mov al,[cs:gsize]
 xor ah,ah
 call buf_num
 mov si,s_x
 mov cx,s_x_end-s_x
 call buf_str
 mov al,[cs:gsize]
 xor ah,ah
 call buf_num
 mov ax,[cs:panel_x]
 mov bx,[cs:panel_y]
 call buf_draw
 ; Züge: n
 call buf_reset
 mov si,s_moves
 mov cx,s_moves_end-s_moves
 call buf_str
 mov ax,[cs:moves]
 call buf_num
 mov ax,[cs:panel_x]
 mov bx,[cs:panel_y]
 add bx,18
 call buf_draw
 ; Verbunden: a von b
 call buf_reset
 mov si,s_conn
 mov cx,s_conn_end-s_conn
 call buf_str
 mov ax,[cs:litcount]
 call buf_num
 mov si,s_of
 mov cx,s_of_end-s_of
 call buf_str
 mov ax,[cs:nn]
 call buf_num
 mov ax,[cs:panel_x]
 mov bx,[cs:panel_y]
 add bx,36
 call buf_draw
%if DEBUG_MOUSE
 call buf_reset
 mov si,s_mouse
 mov cx,s_mouse_end-s_mouse
 call buf_str
 mov ax,[cs:lastmsg]
 call buf_num
 mov ax,[cs:panel_x]
 mov bx,[cs:panel_y]
 add bx,88
 call buf_draw
%endif
 ; status
 cmp byte [cs:shown],0
 jne .shown
 cmp byte [cs:won],0
 je .hints
 mov ax,C_GREEN
 call set_text_color
 call big_font
 mov ax,[cs:panel_x]
 mov bx,[cs:panel_y]
 add bx,62
 mov si,s_won
 mov cx,s_won_end-s_won
 call draw_text
 jmp .hints
.shown:
 mov ax,C_RED
 call set_text_color
 call big_font
 mov ax,[cs:panel_x]
 mov bx,[cs:panel_y]
 add bx,62
 mov si,s_shown
 mov cx,s_shown_end-s_shown
 call draw_text
.hints:
 mov ax,C_DGREY
 call set_text_color
 call ui_font
 mov bx,[cs:panel_y]
 add bx,[cs:hint_off]
 mov si,hints
.hint:
 xor cx,cx
 mov cl,[cs:si]
 jcxz .hints_done
 inc si
 mov ax,[cs:panel_x]
 push si
 push cx
 push bx
 call draw_text
 pop bx
 pop cx
 pop si
 add si,cx
 add bx,[cs:hint_dy]
 jmp .hint
.hints_done:
 ret

; ---------------------------------------------------------------- data
; Strings use the GEOS character set (ä 8A, ö 9A, ü 9F, ß A7).
; LINE stores a length byte in front of the text; a 0 byte ends a list.
%macro LINE 1+
 db %%e-%%s
%%s: db %1
%%e:
%endmacro

%ifdef LANG_EN
title: db 'NET-Game'
title_end:
s_size: db 'Size: '
s_size_end:
s_x: db ' x '
s_x_end:
s_moves: db 'Moves: '
s_moves_end:
s_conn: db 'Connected: '
s_conn_end:
s_of: db ' of '
s_of_end:
s_mouse: db 'Mouse message: '
s_mouse_end:
s_won: db 'Solved!'
s_won_end:
s_shown: db 'Solution'
s_shown_end:
hints:
 LINE 'Left click: rotate anticlockwise'
 LINE 'Right click: rotate clockwise'
 LINE 'Arrow keys: select a tile'
 LINE 'Space or D: rotate clockwise'
 LINE 'A: rotate anticlockwise'
 LINE 'L: lock / unlock a tile'
 LINE 'N: new game'
 LINE 'Goal: connect every tile'
 LINE 'to the server (blue).'
 db 0
%else
title: db 'Net'
title_end:
s_size: db 'Gr',0x9A,0xA7,'e: '
s_size_end:
s_x: db ' x '
s_x_end:
s_moves: db 'Z',0x9F,'ge: '
s_moves_end:
s_conn: db 'Verbunden: '
s_conn_end:
s_of: db ' von '
s_of_end:
s_mouse: db 'Maus-Nachricht: '
s_mouse_end:
s_won: db 'Gel',0x9A,'st!'
s_won_end:
s_shown: db 'L',0x9A,'sung'
s_shown_end:
hints:
 LINE 'Linksklick: Feld links drehen'
 LINE 'Rechtsklick: Feld rechts drehen'
 LINE 'Pfeiltasten: Feld w',0x8A,'hlen'
 LINE 'Leertaste oder D: rechts drehen'
 LINE 'A: links drehen'
 LINE 'L: Feld sperren / freigeben'
 LINE 'N: neues Spiel'
 LINE 'Ziel: jedes Feld mit dem'
 LINE 'Server (blau) verbinden.'
 db 0
%endif

tab_size:  db 5, 7, 9, 11, 13
tab_cell:  db 56, 40, 31, 25, 21
tab_thick: db 8, 6, 5, 4, 3
tab_ebox:  db 22, 16, 13, 10, 9
tab_sbox:  db 28, 20, 17, 13, 11
popcnt:    db 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
; bits: 1 right, 2 up, 4 left, 8 down
rotcw:     db 0,8,1,9,2,10,3,11,4,12,5,13,6,14,7,15
rotccw:    db 0,2,4,6,8,10,12,14,1,3,5,7,9,11,13,15

; ---- state (CS-relative, writable code resource)
seed:     dw 0x1234
sizeidx:  db 1
gsize:    db 7
inited:   db 0
won:      db 0
shown:    db 0
curvis:   db 0
cur_r:    db 3
cur_c:    db 3
tmp_r:    db 0
mdir:     db 0
lastmsg:  dw 0
crow:     db 0
ccol:     db 0
cdir:     db 0
ctile:    db 0
clit:     db 0
boxcol:   db 0
cellw:    dw 40
bsize:    dw 280
view_w:   dw VIEW_W
view_h:   dw VIEW_H
avail_h:  dw 280
ox:       dw 20
oy:       dw 46
panel_x:  dw 318
panel_y:  dw 46
hint_off: dw 110
hint_dy:  dw 16
thick:    dw 6
ebox:     dw 16
sbox:     dw 20
nn:       dw 49
center:   dw 24
cidx:     dw 0
qhead:    dw 0
qtail:    dw 0
iter:     dw 0
moves:    dw 0
litcount: dw 0
pidx:     dw 0
x0:       dw 0
x1:       dw 0
y0:       dw 0
y1:       dw 0
px0:      dw 0
px1:      dw 0
py0:      dw 0
py1:      dw 0
bx0:      dw 0
by0:      dw 0
bsz:      dw 0
blen:     dw 0
buf:      times 40 db 0
tiles:    times MAXNN db 0
sol:      times MAXNN db 0
lit:      times MAXNN db 0
queue:    times MAXNN db 0
%include "berkwidth.inc"
%include "logo.inc"
G1_FINISH
