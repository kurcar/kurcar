const {chromium}=require('playwright');
(async()=>{const b=await chromium.launch();const p=await b.newPage({viewport:{width:1350,height:1000},deviceScaleFactor:2});
await p.goto('file://'+__dirname+'/maqueta.html');await p.waitForTimeout(3000);
await p.screenshot({path:__dirname+'/maqueta.png',fullPage:true});await b.close()})();
