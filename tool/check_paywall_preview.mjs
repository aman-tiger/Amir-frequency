// Local visual QA only; never contacts Qonversion or initiates a purchase.
import fs from 'node:fs';
import path from 'node:path';
import { createRequire } from 'node:module';
const require = createRequire(import.meta.url);
const playwrightPath = process.env.PLAYWRIGHT_MODULE || '/Users/amanyessen/.agents/skills/gstack/node_modules/playwright';
const {chromium} = require(playwrightPath);
const root=path.resolve(import.meta.dirname,'..');
const draft=JSON.parse(fs.readFileSync(path.join(root,'design/qonversion/draft.json'),'utf8'));
const config=JSON.parse(draft.configs);
const records=config.dataSources.find(s=>s.id==='localization').records;
const browser=await chromium.launch({headless:true,executablePath:process.env.CHROMIUM_PATH || '/Users/amanyessen/Library/Caches/ms-playwright/chromium_headless_shell-1228/chrome-headless-shell-mac-arm64/chrome-headless-shell'});
const results=[];
try {
  for(const locale of ['en-US',...records.map(r=>r.id)]) {
    const record=records.find(r=>r.id===locale);
    for(const scale of [1,2]) {
      const page=await browser.newPage({viewport:{width:320,height:568},deviceScaleFactor:1});
      // Fonts use local fallbacks so the capture has no external dependency.
      await page.route(/^https?:/, route=>route.abort());
      await page.goto('file://'+path.join(root,'design/qonversion/preview.html'));
      await page.evaluate(({record,scale})=>{
        for(const [id,text]of Object.entries(record||{})){
          if(id==='id')continue;
          const el=document.getElementById(id);
          if(el)el.textContent=text.replace(/\{\{products\.[^}]+\}\}/g,'{Store price}');
        }
        if(scale===2){
          const ids=['ics5m','ismgw','i9he','izfqh','iykyx','i267x','idi9r','i2s4r','isngk','ic4di','idb4v','ibwo4','iwpkc','i5vyt','i5nj2','iznzg','i42hu','idt2n'];
          for(const id of ids){const el=document.getElementById(id);if(el)el.style.setProperty('font-size',`${parseFloat(getComputedStyle(el).fontSize)*2}px`,'important');}
        }
      },{record,scale});
      const metrics=await page.evaluate(()=>({width:innerWidth,scrollWidth:document.documentElement.scrollWidth,
        close:getComputedStyle(document.getElementById('idgyo')).display!=='none',
        restore:getComputedStyle(document.getElementById('iha96')).display!=='none',
        priceCount:document.body.innerText.match(/Store price/g)?.length||0,
      }));
      results.push({locale,scale,...metrics});
      if(metrics.scrollWidth>metrics.width||!metrics.close||!metrics.restore||metrics.priceCount!==2) throw Error(JSON.stringify(results.at(-1)));
      if(scale===1&&['en-US','ru-RU','de-DE'].includes(locale)) {
        await page.setViewportSize({width:390,height:844});
        await page.screenshot({path:path.join(root,`design/qonversion/paywall-${locale}.png`),fullPage:true});
      }
      await page.close();
    }
  }
  fs.writeFileSync(path.join(root,'design/qonversion/layout-checks.json'),JSON.stringify(results,null,2)+'\n');
  console.log(`PASS: ${results.length} preview checks, 12 locales at 100%/200% text, width 320.`);
} finally {await browser.close();}
