// Genera supabase/catalogo.sql con los datos oficiales de todas las cartas del juego
// (STARTER + PRIZES + CATALOG de index.html). Supabase usa ese catálogo para que en el
// mercadillo solo se puedan cambiar cartas reales, con sus datos de verdad.
// Uso (desde la carpeta del proyecto):  node herramientas/generar-catalogo.js
// Después: pegar supabase/catalogo.sql en el SQL Editor de Supabase y darle a Run.
const {chromium}=require('playwright');
const fs=require('fs'),path=require('path');
const raiz=path.join(__dirname,'..');
(async()=>{
  const b=await chromium.launch();const p=await b.newPage();
  await p.route(/^https?:\/\//,r=>r.abort()); // sin internet: solo queremos leer los datos
  await p.goto('file://'+path.join(raiz,'index.html'));await p.waitForTimeout(1500);
  const m=await p.evaluate(()=>{const m={};
    for(const c of [...STARTER,...PRIZES,...CATALOG]){const k=(c.marca+" "+c.modelo).trim();if(!m[k])m[k]=snapCard(c)}
    return m});
  await b.close();
  const json=JSON.stringify(m).replace(/\$/g,'');
  const sql=`-- KURCAR: catálogo oficial de cartas (generado con herramientas/generar-catalogo.js, NO editar a mano).
-- En el mercadillo solo se pueden cambiar cartas de este catálogo, y siempre con estos datos.
-- Se puede ejecutar varias veces sin error. Hay que volver a generarlo y ejecutarlo al añadir coches nuevos.
create table if not exists public.kurcar_catalogo (
  clave text primary key,   -- "Marca Modelo"
  datos jsonb not null
);
alter table public.kurcar_catalogo enable row level security;
revoke all on public.kurcar_catalogo from anon, authenticated;   -- solo lo leen las operaciones del mercadillo

insert into public.kurcar_catalogo (clave, datos)
select key, value from jsonb_each($catalogo$${json}$catalogo$::jsonb)
on conflict (clave) do update set datos = excluded.datos;
`;
  fs.writeFileSync(path.join(raiz,'supabase','catalogo.sql'),sql);
  console.log(Object.keys(m).length+' cartas en supabase/catalogo.sql');
})();
