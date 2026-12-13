// Temporadas del álbum: comprueba que cada coche con foto tiene temporada y dice cuál poner a los nuevos.
// Uso (desde la carpeta del proyecto):  node herramientas/temporadas.js
//  - "temporada para coches nuevos: N" → al añadir un coche (o una foto a uno que no la tenía), apuntarlo en
//    TEMP_COCHE de index.html así:  "Marca Modelo":N,
//  - Si sale "SIN TEMPORADA", esos coches se han colado en un álbum ya cerrado: apuntarlos en TEMP_COCHE.
// herramientas/temporada1.txt = los coches de la temporada 1 (congelada el 13-12-2026). No tocarlo.
const {chromium}=require('playwright');
const fs=require('fs'),path=require('path');
const raiz=path.join(__dirname,'..');
(async()=>{
  const b=await chromium.launch();const p=await b.newPage();
  await p.route(/^https?:\/\//,r=>r.abort());
  await p.goto('file://'+path.join(raiz,'index.html'));await p.waitForTimeout(1500);
  const d=await p.evaluate(()=>({hoy:TEMP_HOY,fin:tempFin(TEMP_HOY),todos:[...new Set(PACKPOOL_TODO.map(kOf))],tc:TEMP_COCHE}));
  await b.close();
  const f=path.join(__dirname,'temporada1.txt');
  if(process.argv[2]==='--congelar'){fs.writeFileSync(f,d.todos.filter(k=>!d.tc[k]).sort().join('\n')+'\n');console.log('temporada 1 congelada:',d.todos.length,'coches');return}
  const t1=new Set(fs.readFileSync(f,'utf8').split('\n').filter(Boolean));
  const sin=d.todos.filter(k=>!t1.has(k)&&!d.tc[k]);
  const malT1=Object.keys(d.tc).filter(k=>t1.has(k));
  const porT={};d.todos.forEach(k=>{const t=d.tc[k]||1;porT[t]=(porT[t]||0)+1});
  console.log(`hoy: temporada ${d.hoy} (hasta el ${d.fin})`);
  console.log('coches por temporada:',JSON.stringify(porT));
  console.log(`temporada para coches nuevos: ${d.hoy+1}`);
  if(sin.length)console.log('SIN TEMPORADA (apuntar en TEMP_COCHE con '+(d.hoy+1)+'):\n  '+sin.join('\n  '));
  if(malT1.length)console.log('OJO: son de la temporada 1 pero están en TEMP_COCHE:\n  '+malT1.join('\n  '));
  if(!sin.length&&!malT1.length)console.log('todo bien');
  process.exitCode=sin.length||malT1.length?1:0;
})();
