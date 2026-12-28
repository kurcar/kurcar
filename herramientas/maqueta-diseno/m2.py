# genera maqueta.html con 3 pantallas x 2 estilos
cars=[("Lamborghini","Countach 5000 QV","lamborghini-countach-5000-qv.jpg",98,"legendaria","it",455),
("Ferrari","F40","ferrari-f40.jpg",97,"legendaria","it",478),("Porsche","911 Turbo","porsche-turbo.jpg",92,"legendaria","de",260),
("BMW","3.0 CSL","bmw-3-0-csl.jpg",85,"epica","de",206),("Lancia","Delta HF Integrale","lancia-delta-hf-integrale.jpg",84,"epica","it",210),
("Seat","Ibiza Cupra 1.8T","seat-ibiza-cupra-1-8t.jpg",71,"rara","es",156),("Ford","Escort RS 2000","ford-escort-rs-2000.jpg",70,"rara","de",110),
("Seat","600 E","seat-600-e.jpg",48,"comun","es",25),("Opel","Corsa 1.2 16V","opel-corsa-1-2-16v.jpg",53,"comun","de",75),
("Seat","Panda 40","seat-panda-40.jpg",44,"comun","es",34)]
RN={"legendaria":"Legendaria","epica":"Épica","rara":"Rara","comun":"Común"}
FLAG={"it":'<i class="fl"><b style="background:#159947"></b><b style="background:#fff"></b><b style="background:#d32f2f"></b></i>',
"de":'<i class="fl h"><b style="background:#111"></b><b style="background:#d00"></b><b style="background:#fc0"></b></i>',
"es":'<i class="fl h"><b style="background:#c60b1e"></b><b style="background:#ffc400;flex:2"></b><b style="background:#c60b1e"></b></i>'}
ic={
"garaje":'<path d="M3 10l9-6 9 6v10H3z"/><path d="M7 20v-6h10v6M7 17h10"/>',
"retos":'<path d="M8 4h8v5a4 4 0 0 1-8 0z"/><path d="M8 6H5a3 3 0 0 0 3 4M16 6h3a3 3 0 0 1-3 4M12 13v4M8 20h8"/>',
"cazar":'<path d="M4 8h3l2-3h6l2 3h3v11H4z"/><circle cx="12" cy="13" r="3.5"/>',
"batalla":'<path d="M5 19L19 5M15 5h4v4M19 19L5 5M5 9V5h4"/>',
"album":'<path d="M4 5a2 2 0 0 1 2-2h13v16H6a2 2 0 0 0-2 2z"/><path d="M4 19V5M9 7h6"/>',
"fuego":'<path d="M12 3c1 4 6 5 6 11a6 6 0 0 1-12 0c0-3 2-5 3-6 0 2 1 3 2 3 0-3-1-5 1-8z"/>',
"reloj":'<circle cx="12" cy="12" r="8"/><path d="M12 8v4l3 2"/>',
"rayo":'<path d="M13 3L5 14h6l-1 7 8-11h-6z"/>',
"copa":'<path d="M8 4h8v5a4 4 0 0 1-8 0z"/><path d="M12 13v4M8 20h8"/>',
"gente":'<circle cx="9" cy="9" r="3"/><circle cx="17" cy="10" r="2.5"/><path d="M3 19c0-3 3-5 6-5s6 2 6 5M15 15c3 0 6 1 6 4"/>',
"mundo":'<circle cx="12" cy="12" r="8"/><path d="M4 12h16M12 4c3 3 3 13 0 16M12 4c-3 3-3 13 0 16"/>',
"trebol":'<circle cx="9" cy="9" r="3"/><circle cx="15" cy="9" r="3"/><circle cx="12" cy="14" r="3"/><path d="M12 16v5"/>',
"corona":'<path d="M4 8l4 4 4-7 4 7 4-4-2 10H6z"/>'}
def I(n,c=""):return f'<svg class="ic {c}" viewBox="0 0 24 24">{ic[n]}</svg>'
def mini(c,i=0):
    m,mo,f,me,r,p,cv=c
    return f'<div class="mc r-{r}"><div class="mc-ph" style="background-image:url(photos/{f})"></div><div class="mc-me"><b>{me}</b><small>media</small></div>{FLAG[p]}<div class="mc-n"><small>{m}</small><b>{mo}</b></div></div>'
def big(c):
    m,mo,f,me,r,p,cv=c
    return f'''<div class="bc r-{r}"><div class="bc-ph" style="background-image:url(photos/{f})"></div><div class="bc-shine"></div>
<div class="bc-top"><div class="mc-me"><b>{me}</b><small>media</small></div><span class="rz">{RN[r]}</span></div>
<div class="bc-bot">{FLAG[p]}<div><small>{m} · 1985</small><b>{mo}</b></div><span class="cv">{cv}<small>CV</small></span></div></div>'''
head='''<div class="hd"><div class="logo">KUR<span>CAR</span></div><div class="hd-r"><span class="chip">'''+I("fuego")+'''<b>12</b></span><span class="lv"><b>9</b></span></div></div>'''
def nav(act):
    o='<nav>'
    for t,n in [("garaje","Garaje"),("retos","Retos"),("cazar",""),("batalla","Batalla"),("album","Álbum")]:
        if t=="cazar":o+=f'<a class="cam">{I("cazar")}</a>'
        else:o+=f'<a class="{"on" if t==act else ""}">{I(t)}<span>{n}</span>{"<i class=dot></i>" if t=="retos" else ""}</a>'
    return o+'</nav>'
def garaje():
    return head+f'''<main><div class="tt"><h1>Tu garaje</h1><p>64 coches · 11 países · 8 cazados</p></div>
<div class="seg"><a class="on">Todos</a><a>Cazados</a><a>Cromos</a><a>Repes 6</a></div>
<p class="lbl">La joya de tu garaje</p>{big(cars[0])}
<div class="rowh"><p class="lbl">Recientes</p><a class="more">Ver todo</a></div>
<div class="grid">{''.join(mini(c) for c in cars[2:8])}</div></main>'''+nav("garaje")
def retos():
    return head+'''<main><div class="tt"><h1>Retos</h1><p>Se renuevan en 6 h 12 min</p></div>
<div class="pack-hero"><div class="packs"><div class="pk p3"></div><div class="pk p2"></div><div class="pk p1"><span class="pk-k">KUR<span>CAR</span></span><span class="pk-t">Sobre de plata</span><span class="pk-n">3 cromos</span></div></div>
<div class="ph-tx"><b>3 sobres</b><small>esperando a que los abras</small><button class="pri">Abrir</button></div></div>
<p class="lbl">Hoy</p><div class="tasks">
<div class="tk done"><div class="ring" style="--v:100"><span>✓</span></div><div><b>Caza 2 coches</b><small>1 cromo</small></div><button class="claim">Recoger</button></div>
<div class="tk"><div class="ring" style="--v:50"><span>1/2</span></div><div><b>Gana una batalla</b><small>1 cromo · difícil</small></div></div>
<div class="tk"><div class="ring" style="--v:0"><span>0/3</span></div><div><b>Abre 3 sobres</b><small>1 cromo</small></div></div></div>
<div class="stats"><div class="st">'''+I("fuego")+'''<b>12</b><small>días de racha</small></div><div class="st">'''+I("rayo")+'''<b>6/40</b><small>pase</small></div><div class="st">'''+I("trebol")+'''<b>51</b><small>suerte</small></div></div>
</main>'''+nav("retos")
def batalla():
    fan=''.join(f'<div class="fan f{i}">{mini(c)}</div>' for i,c in enumerate([cars[3],cars[5],cars[2],cars[4],cars[6]]))
    return head+f'''<main><div class="tt"><h1>Batalla</h1><p>Elige 5 cartas y gana 2 de 3 rondas</p></div>
<div class="arena"><div class="fanbox">{fan}</div><div class="vs">VS</div><div class="rival"><div class="cpu">?</div><small>La máquina · nivel 9</small></div></div>
<div class="seg modo"><a class="on">Amistoso</a><a>A muerte</a><a>Extremo</a></div>
<div class="cat"><span>Categoría de hoy</span><b>Solo alemanes ★★</b><small>Si ganas: sobre básico</small></div>
<button class="pri big">Jugar</button>
<div class="tiles"><div class="tl">{I("mundo")}<b>En línea</b><small>Reta a un amigo</small></div><div class="tl">{I("copa")}<b>Liga</b><small>Plata · 4.º</small></div><div class="tl">{I("corona")}<b>Rey</b><small>de Chamberí</small></div></div></main>'''+nav("batalla")
def album():
    pg=''.join(f'<div class="sl pg">{mini(c)}</div>' for c in [cars[7],cars[9],cars[8]])
    return head+f'''<main><div class="alb-h"><div><b>Álbum</b><br><small>Temporada 1 · quedan 29 días</small></div><div style="text-align:right"><b style="font-size:30px">70</b><small> / 181</small></div></div>
<div class="alb-bar"><i></i></div><div class="tabs"><a class="on">Compactos 15/29</a><a>Berlinas 5/9</a><a>SUV 2/14</a></div>
<div class="pag"><h3>Compactos y utilitarios</h3><p>15 de 29 · premio: sobre de plata</p><div class="slots">{pg}
<div class="sl go"><b>4</b>Fiat Punto 1.2<em>¡Pégalo!</em></div><div class="sl"><b>5</b>Seat Ibiza 1.9 TDI</div><div class="sl"><b>6</b>Opel Astra 1.6</div></div></div></main>'''+nav("album")
css=open('m.css').read()
html=f'''<!doctype html><meta charset=utf-8><link rel=stylesheet href="https://fonts.googleapis.com/css2?family=Archivo:wght@400;600;800;900&family=Barlow+Condensed:ital,wght@0,600;0,800;1,800;1,900&family=Rubik:wght@400;600;800&family=Bungee&family=Alfa+Slab+One&display=block"><style>{css}</style><body>'''
html+='<h2 class="stt">Mezcla: base A con cromos y sobres de B (y el Álbum en papel)</h2><div class="row">'+''.join(f'<div class="phone {st}">{f()}</div>' for st,f in (("A M",garaje),("A M",retos),("B",album)))+'</div>'
open('maqueta.html','w').write(html+'</body>')
