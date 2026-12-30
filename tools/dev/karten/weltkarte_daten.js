// World map: data and height model (pure, without DOM).
// Source of the world map; tools/dev/karten/export_world.js exports it to
// resources/world/. Coordinates in meters: x = east, z = south.
'use strict';

// ---------- Farben (angelehnt an NeonPalette) ----------
const C = {
  land:'#0f1517', plateau:'#151e22', t1:'#1a2331', t2:'#253246', t3:'#34445e', snow:'#9aa6c4',
  water:'#1d5f80', waterEdge:'#22e7ff', field:'#3a2c18', fieldRow:'#22190d', meadow:'#1d3322',
  forest:'#17301f', forestDot:'#2c4a34', dead:'#2b2a26', waste:'#3a2a1c', salt:'#6d6458',
  pink:'#ff2fd0', cyan:'#22e7ff', yellow:'#ffe14a', green:'#7cff4f', orange:'#ff6a2a', violet:'#a05cff',
  highway:'#ffe14a', road:'#c9c2e8', rail:'#ff8bf0', zone:'#c6ff2a'
};

// ---------- Helfer ----------
function rng(s){return()=>{s|=0;s=s+0x6D2B79F5|0;let t=Math.imul(s^s>>>15,1|s);t=t+Math.imul(t^t>>>7,61|t)^t;return((t^t>>>14)>>>0)/4294967296;};}
function blob(cx,cy,rx,n,seed,j=0.22,ry=rx){const r=rng(seed),p=[];for(let i=0;i<n;i++){const a=i/n*Math.PI*2,f=1+j*(r()*2-1);p.push([cx+Math.cos(a)*rx*f,cy+Math.sin(a)*ry*f]);}return p;}
function rectPts([x,y,w,h]){return[[x,y],[x+w,y],[x+w,y+h],[x,y+h]];}
function area(p){let s=0;for(let i=0;i<p.length;i++){const a=p[i],b=p[(i+1)%p.length];s+=a[0]*b[1]-b[0]*a[1];}return Math.abs(s)/2/1e6;}
function centroid(p){let x=0,y=0;for(const q of p){x+=q[0];y+=q[1];}return[x/p.length,y/p.length];}

const KIND = {
  core:    {name:'Innenstadt / Türme', color:C.pink},
  center:  {name:'Stadtmitte',         color:C.violet},
  docks:   {name:'Hafen & Docks',      color:C.cyan},
  industry:{name:'Industrie',          color:C.orange},
  slum:    {name:'Slums',              color:'#d0462e'},
  housing: {name:'Wohnblocks',         color:'#4fa8ff'},
  suburb:  {name:'Vorstadt',           color:C.green},
  rich:    {name:'Villen',             color:C.yellow},
};
const REGION = {W:'Kronland (West)', O:'Velatal (Ost)'};

// ---------- Data: everything in meters (x east, z south) ----------
const VELA = [[880,-4380],[650,-3800],[1050,-3100],[700,-2400],[950,-1700],[720,-1100],[600,-650],[300,-520],
  [-200,-520],[-650,-480],[-950,-250],[-1050,350],[-900,1100],[-1250,1800],[-1000,2600],[-1450,3300],[-1300,4100],[-1700,5000]];
const SILBER = [[-3800,-3500],[-3300,-2900],[-3000,-2300],[-2500,-1900],[-2200,-1500],[-1850,-1250],[-1790,-1215],[-1520,-1060],[-1250,-850],[-960,-420]];

const LAND = [
  // Fields (strips at angle a), meadows, forest, wasteland
  {k:'field', a:15, r:'O', pts:[[2200,2000],[2800,1850],[3000,2500],[2300,2700]]},
  {k:'field', a:-30,r:'O', pts:[[3000,1750],[3700,1650],[3850,2200],[3000,2400]]},
  {k:'field', a:60, r:'O', pts:[[3900,1100],[4600,900],[5000,1450],[5000,2200],[4000,2300]]},
  {k:'field', a:80, r:'O', pts:[[1950,2900],[2600,2750],[2550,3200],[1800,3350]]},
  {k:'field', a:0,  r:'O', pts:[[-700,3050],[300,3000],[400,3500],[-500,3700],[-800,3400]]},
  {k:'field', a:40, r:'O', pts:[[700,3050],[1500,3000],[1500,3600],[700,3700]]},
  {k:'field', a:20, r:'W', pts:[[-4800,-1900],[-4050,-2150],[-3900,-1700],[-4650,-1450]]},
  {k:'field', a:-15,r:'W', pts:[[-4700,-450],[-4000,-550],[-3950,50],[-4700,250]]},
  {k:'field', a:50, r:'W', pts:[[-2950,-1800],[-2450,-1750],[-2350,-1250],[-2850,-1100]]},
  {k:'field', a:10, r:'W', pts:[[-2250,3150],[-1600,2950],[-1500,3400],[-1950,3550]]},
  {k:'meadow', r:'O', pts:[[4450,550],[5000,450],[5000,1000],[4500,1050]]},
  {k:'meadow', r:'W', pts:[[-3300,-1700],[-2950,-1950],[-2950,-1150],[-3600,-500],[-3900,-600],[-3600,-1300]]},
  {k:'meadow', r:'W', pts:[[-4500,-2400],[-3900,-2600],[-3500,-2300],[-3900,-2000],[-4400,-2050]]},
  {k:'forest', r:'O', name:'Dunkelwald', pts:[[3000,-2300],[4000,-2100],[5000,-1900],[5000,-300],[4400,-350],[3600,-500],[3250,-700],[3300,-1300],[2900,-1700]]},
  {k:'forest', r:'O', pts:[[1700,-3400],[2500,-3000],[3000,-2600],[2600,-2250],[1900,-2350],[1500,-2800]]},
  {k:'forest', r:'O', pts:[[1700,3500],[2400,3400],[2300,3900],[1600,4300],[1200,3950]]},
  {k:'forest', r:'O', pts:[[-200,3850],[900,3900],[1100,4500],[300,4900],[-600,4700]]},
  {k:'forest', r:'W', name:'Schleierwald', pts:[[-2400,-2900],[-1600,-2550],[-1300,-1850],[-1200,-1300],[-1550,-700],[-1950,-620],[-2050,-1000],[-1950,-1700],[-2300,-2300]]},
  {k:'forest', r:'W', pts:[[-4650,700],[-4150,250],[-3800,420],[-4050,850],[-4500,1000]]},
  {k:'dead',   r:'O', name:'Rotwald (abgestorben)', pts:[[3950,2550],[4800,2450],[5000,3200],[4400,3300],[4000,3000]]},
  {k:'waste',  r:'W', name:'Rostebene', pts:[[-5000,2950],[-4300,2750],[-3750,3150],[-2950,3350],[-2300,3150],[-1950,3550],[-2100,4250],[-2350,5000],[-5000,5000]]},
  {k:'salt',   r:'W', name:'Salzpfanne', pts:[[-4300,3900],[-3800,3700],[-3400,3950],[-3500,4400],[-4100,4450]]},
];

const LAKES = [
  {name:'Bergsee', r:'O', desc:'Stausee im Hochtal, Quelle der Vela. Staumauer am Südende.', c:[820,-4650], rx:420, ry:260, seed:3},
  {name:'Fallsee', r:'W', desc:'Becken unter dem Schleierfall, Gischt und Nebel.', c:[-1500,-1060], rx:240, ry:200, seed:7},
  {name:'Birkensee', r:'W', desc:'Flacher See auf der Hochebene, Badestelle und Fischerhütten.', c:[-3950,-1100], rx:360, ry:260, seed:11},
  {name:'Spiegelsee', r:'O', desc:'Großer klarer See östlich von Neontal, Villenufer.', c:[2620,-900], rx:420, ry:330, seed:5},
  {name:'Kühlsee', r:'O', desc:'Kühlwasserbecken des Reaktors. Verseucht, leuchtet nachts grünlich.', c:[3250,3500], rx:330, ry:240, seed:9, toxic:true},
  {name:'Kronbecken', r:'W', desc:'Trinkwasserspeicher auf dem Kronberg-Plateau.', c:[-3350,1150], rx:130, ry:100, seed:2},
  {name:'Moorsee', r:'O', desc:'Kleiner dunkler See im Dunkelwald.', c:[4050,-1250], rx:200, ry:150, seed:4},
];

const DISTRICTS = [
  // Neontal (valley city, east) - the city is a core of the game world
  {city:'Neontal', k:'center', name:'Mitte (heutiges Raster)', r:'O', rect:[-452,-452,904,904], desc:'Die heutige Spielkarte: 17 × 17 Straßen, 904 m Kante. Bleibt unverändert und wird zur Mitte von Neontal.'},
  {city:'Neontal', k:'core', inner:true, name:'Türmeviertel', r:'O', rect:[-236,-236,472,472], desc:'Heutiger Hochhauskern (±236 m). Neon, Hochhäuser, dichtester Verkehr.'},
  {city:'Neontal', k:'docks', name:'Velahafen', r:'O', pts:[[-880,-420],[-470,-460],[-470,420],[-930,430],[-990,150],[-930,-200]], desc:'Flusshafen am Westrand: Kräne, Container, Lagerhallen, Nachtmärkte.'},
  {city:'Neontal', k:'suburb', name:'Velahang', r:'O', pts:[[650,-620],[1250,-650],[1500,-1100],[1450,-1700],[1050,-1700],[850,-1150]], desc:'Nördliche Vorstadt am Osthang über der Vela, Blick auf den Schleierfall. Die Passstraße ist ihre Hauptstraße.'},
  {city:'Neontal', k:'industry', name:'Industrie Ost', r:'O', pts:[[470,-430],[1100,-560],[1750,-450],[1900,200],[1700,550],[1000,450],[470,350]], desc:'Fabriken, Güterbahnhof, Kraftwerk der Stadt. Schornsteine mit Blinklichtern.'},
  {city:'Neontal', k:'center', name:'Ostend', r:'O', pts:[[1900,-350],[2700,-380],[3200,-150],[3300,500],[2800,800],[2000,600],[1950,200]], desc:'Neue Geschäftsstadt am Südufer des Spiegelsees: Glastürme, Konzernzentralen, Hotels, Einkaufsmeile. Die zweite Skyline von Neontal.'},
  {city:'Neontal', k:'core', inner:true, name:'Ostend-Türme', r:'O', blob:[2600,180,300,9,31], desc:'Wolkenkratzer-Cluster der Konzerne, höher als die alte Mitte.'},
  {city:'Neontal', k:'slum', name:'Blechviertel', r:'O', pts:[[490,420],[1050,500],[1300,720],[1200,1150],[760,1230],[500,960]], desc:'Wellblech, Container-Wohnungen, Garküchen. Zwischen Industrie, Bahn und Autobahn eingeklemmt.'},
  {city:'Neontal', k:'slum', name:'Rostgürtel', r:'O', pts:[[1750,620],[2600,880],[2750,1150],[2200,1380],[1500,1250],[1350,850]], desc:'Verfallene Arbeitersiedlung an der Kornbahn, besetzte Fabrikhallen, Banden, Straßenmärkte.'},
  {city:'Neontal', k:'slum', name:'Brückenviertel', r:'O', pts:[[-900,480],[-470,470],[-450,900],[-650,1300],[-880,1250],[-960,850]], desc:'Slum unter der Velabrücke am Ufer. Schwarzmarkt, Hausboote, improvisierte Neonschilder.'},
  {city:'Neontal', k:'housing', name:'Südstadt', r:'O', pts:[[-430,470],[470,470],[480,980],[700,1300],[-640,1310],[-440,900]], desc:'Plattenbauten und Wohnblöcke, Einkaufsstraße, U-Bahn-Endhalt.'},
  {city:'Neontal', k:'suburb', name:'Gartenstadt', r:'O', pts:[[-800,1700],[-640,1340],[700,1330],[1350,1300],[1900,1650],[2100,2200],[1700,2800],[700,2950],[-300,2900],[-850,2400]], desc:'Große Vorstadt mit Einfamilienhäusern, Schulen, Einkaufszentrum und Parkplätzen. Die Autobahn schneidet sie in zwei Hälften.'},
  {city:'Neontal', k:'housing', inner:true, name:'Kornring', r:'O', pts:[[1300,1700],[1850,1700],[2000,2200],[1450,2300]], desc:'Hochhaussiedlung aus den 70ern am Autobahnkreuz, Betonringe um einen Innenhof.'},
  {city:'Neontal', k:'suburb', name:'Lindenhain', r:'O', pts:[[3300,-100],[4100,-50],[4400,500],[4100,1050],[3400,1000],[3250,500]], desc:'Östliche Vorstadt, Reihenhäuser, Sportplatz, Tankstellen an der Oststraße.'},
  {city:'Neontal', k:'industry', name:'Logistikpark', r:'O', pts:[[2900,1050],[3700,1050],[3900,1500],[3100,1650],[2800,1400]], desc:'Lagerhallen, Lkw-Höfe und Containerterminal direkt an der A1.'},
  {city:'Neontal', k:'rich', name:'Seeterrassen', r:'O', pts:[[1850,-1500],[2350,-1750],[3000,-1650],[3200,-1300],[2700,-1320],[2250,-1150],[2150,-750],[1800,-850]], desc:'Villen am West- und Nordufer des Spiegelsees mit Bootshäusern und Privatstraßen.'},
  // Kronhöhe (mountain city, west)
  {city:'Kronhöhe', k:'core', inner:true, name:'Kronring', r:'W', blob:[-3000,1450,400,10,21], desc:'Hochhauskern auf dem Gipfelplateau. Die Türme sind von überall auf der Karte zu sehen.'},
  {city:'Kronhöhe', k:'center', name:'Oberstadt', r:'W', blob:[-3000,1450,880,14,22,0.12], desc:'Dichte Altstadt auf dem Plateau: enge Gassen, Treppen, Brücken zwischen Häusern.'},
  {city:'Kronhöhe', k:'housing', name:'Sattelstadt', r:'W', pts:[[-3800,-50],[-3100,-350],[-2400,-250],[-2150,150],[-2700,250],[-3500,280]], desc:'Wohnblocks auf dem Sattel zwischen Kronberg und Hochebene, Busbahnhof, Märkte.'},
  {city:'Kronhöhe', k:'rich', name:'Terrassen', r:'W', pts:[[-3950,1250],[-3900,700],[-3450,330],[-2800,280],[-2500,420],[-2850,600],[-3350,640],[-3720,950]], desc:'Reiche Hangvillen nach Norden, Blick über das ganze Velatal.'},
  {city:'Kronhöhe', k:'suburb', name:'Westhang', r:'W', pts:[[-4600,1200],[-4100,900],[-3900,1350],[-4000,1900],[-4500,2000],[-4750,1600]], desc:'Vorstadt am Westhang, Serpentinenstraßen, Gärten auf Terrassen.'},
  {city:'Kronhöhe', k:'slum', name:'Fußviertel', r:'W', pts:[[-2450,2050],[-2150,1900],[-1950,2400],[-2000,2850],[-2450,2950],[-2750,2450]], desc:'Wild gewachsene Hangsiedlung am Südosthang, Treppen statt Straßen, Seilbahnpfeiler mitten drin.'},
  {city:'Kronhöhe', k:'suburb', name:'Kronau', r:'W', pts:[[-2200,1150],[-1700,900],[-1250,1150],[-1300,2000],[-1550,2350],[-1900,2300],[-2150,1800]], desc:'Vorstadt am Fuß des Bergs: Bahnhof, Talstation der Seilbahn, Autobahnanschluss.'},
  {city:'Kronhöhe', k:'industry', name:'Minenviertel', r:'W', pts:[[-3550,2350],[-2950,2400],[-2700,2900],[-3200,3150],[-3700,2900]], desc:'Steinbrüche und Minen am Südhang zur Rostebene, Förderbänder, Arbeiterbaracken.'},
  {city:'Kronhöhe', k:'slum', name:'Schuttstadt', r:'W', pts:[[-4100,2600],[-3600,2450],[-3700,2950],[-4200,3100],[-4500,2850]], desc:'Barackenstadt der Minenarbeiter am Rand der Rostebene, Schrottbauten, Staub.'},
];

const PLACES = [ // Villages and small places
  {name:'Mühlbach', r:'O', p:[1250,-2300], desc:'Dorf an der Vela, alte Mühle, Tankstelle an der Passstraße.'},
  {name:'Haselgrund', r:'O', p:[4300,-900], desc:'Walddorf am Rand des Dunkelwalds, Sägewerk.'},
  {name:'Weidenfeld', r:'O', p:[4300,1650], desc:'Bauerndorf mit Silos, Kornspeicher und Viehweiden.'},
  {name:'Kornau', r:'O', p:[2700,2050], desc:'Größeres Dorf mitten in der Kornebene, Markt und Bahnhaltepunkt.'},
  {name:'Lerchenau', r:'O', p:[1100,3300], desc:'Dorf südlich von Neontal, letzte Siedlung vor der Sperrzone.'},
  {name:'Grauweiler', r:'O', p:[2900,4400], desc:'Seit dem Reaktorunglück verlassen. Leere Häuser, Spielplatz, stehengebliebene Uhren.', ghost:true},
  {name:'Passhütte', r:'O', p:[2200,-4200], desc:'Raststation am Pass, Tunnelportal nach Norden.'},
  {name:'Felsried', r:'W', p:[-3600,-2700], desc:'Bergdorf am Fuß der Grauzinnen, Almhütten.'},
  {name:'Birkenried', r:'W', p:[-3300,-850], desc:'Dorf auf der Hochebene am Birkensee, Ackerbau und Pferdezucht.'},
  {name:'Fallgrund', r:'W', p:[-1200,-1400], desc:'Kleiner Ort unter dem Wasserfall, Aussichtsplattform, Touristen.'},
  {name:'Steinfurt', r:'W', p:[-1800,3600], desc:'Alte Furt mit Steinbrücke über die Vela, Grenzort zum Ödland.'},
  {name:'Staubkreuz', r:'W', p:[-2650,4000], desc:'Außenposten in der Rostebene: Tankstelle, Schrottplatz, Motel.'},
];

const ROADS = [
  {k:'highway', name:'A1 Kronbahn', pts:[[5000,800],[3900,850],[2900,1250],[1900,1500],[900,1430],[0,1480],[-700,1450],[-1300,1550],[-1600,1900],[-1700,2400],[-1950,2950],[-2600,3300],[-3500,3250],[-4300,3050],[-5000,3150]]},
  {k:'road', name:'Passstraße', pts:[[600,-560],[900,-950],[1150,-1600],[1250,-2300],[1500,-3000],[1800,-3600],[2200,-4200],[2500,-5000]]},
  {k:'road', name:'Steilwandstraße', pts:[[150,-450],[150,-700],[-300,-880],[-900,-1150],[-1200,-1400],[-1550,-1750],[-1750,-2150],[-1950,-2300],[-1750,-2450],[-2100,-2600],[-2700,-2500],[-3300,-2700],[-3600,-2700]]},
  {k:'road', name:'Hochebenenstraße', pts:[[-2100,-2600],[-2550,-1650],[-3300,-850],[-3450,-200],[-3200,350],[-3000,650]]},
  {k:'road', name:'Kronserpentine', pts:[[-1700,1500],[-2000,1350],[-1880,1150],[-2200,1050],[-2080,850],[-2450,780],[-2700,950]]},
  {k:'road', name:'Oststraße', pts:[[1800,0],[2500,250],[3000,100],[3450,-250],[4200,200],[5000,100]]},
  {k:'road', name:'Seeweg', pts:[[1300,-400],[1750,-900],[2100,-1250]]},
  {k:'road', name:'Südstraße', pts:[[0,1300],[0,2100],[-200,2800],[100,3500],[-200,4300],[-100,5000]]},
  {k:'road', name:'Kornstraße', pts:[[1900,1500],[2300,1800],[2700,2050],[3500,1800],[4300,1650],[5000,1750]]},
  {k:'road', name:'Lerchenweg', pts:[[0,2900],[1100,3300],[1900,3150],[2650,3050]]},
  {k:'closed', name:'Sperrstraße (gesperrt)', pts:[[2650,3050],[2900,3600],[2900,4400]]},
  {k:'closed', name:'Werkstraße (gesperrt)', pts:[[2900,3600],[3600,3950],[4150,4150]]},
  {k:'road', name:'Furtstraße', pts:[[-1950,2950],[-1800,3600],[-1400,3700],[-800,3850],[100,3500]]},
  {k:'road', name:'Ödlandpiste', pts:[[-2600,3300],[-2650,4000],[-2900,4500],[-2800,5000]]},
  {k:'track', name:'Feldweg', pts:[[-2650,4000],[-3100,4300]]},
  {k:'track', name:'Feldweg', pts:[[-3300,-850],[-3950,-1450],[-4500,-1700]]},
  {k:'track', name:'Feldweg', pts:[[2700,2050],[2300,2400],[2000,2900]]},
  {k:'rail', name:'Talbahn', pts:[[5000,-250],[3800,-450],[2700,-250],[1800,80],[1000,180],[400,260],[0,330],[-600,620],[-1050,900],[-1500,1150],[-1800,1300]]},
  {k:'rail', name:'Kornbahn', pts:[[1800,80],[2300,900],[2700,2050],[3200,2600],[3500,3200]]},
  {k:'cable', name:'Kronseilbahn', pts:[[-1800,1350],[-2900,1450]]},
];

const POIS = [
  {ic:'fall', name:'Schleierfall', r:'W', p:[-1850,-1250], desc:'Wasserfall: Der Silberlauf stürzt rund 80 m von der Hochebene ins Velatal. Wahrzeichen der Karte.'},
  {ic:'nuke', name:'Reaktor Ostwind-3', r:'O', p:[4150,4150], desc:'Kernkraftwerk, seit dem Unglück stillgelegt. Kühlturm halb eingestürzt, Sarkophag im Bau.'},
  {ic:'gate', name:'Kontrollpunkt Süd', r:'O', p:[2650,3050], desc:'Militärsperre am Rand der Sperrzone. Zäune, Scheinwerfer, Geigerzähler-Schilder.'},
  {ic:'dam', name:'Bergsee-Staumauer', r:'O', p:[880,-4380], desc:'Staumauer im Hochtal, Wasserkraftwerk, Straße über die Mauerkrone.'},
  {ic:'bridge', name:'Velabrücke', r:'O', p:[-1080,1520], desc:'Autobahnbrücke über die Vela, verbindet beide Regionen. Darunter das Brückenviertel.'},
  {ic:'bridge', name:'Nordbrücke', r:'O', p:[150,-520], desc:'Stadtbrücke vom Raster nach Norden, Richtung Wasserfall und Hochebene.'},
  {ic:'bridge', name:'Bahnbrücke', r:'O', p:[-1030,900], desc:'Eisenbahnbrücke der Talbahn.'},
  {ic:'bridge', name:'Alte Steinbrücke', r:'W', p:[-1400,3700], desc:'Schmale Steinbrücke bei Steinfurt, nur einspurig.'},
  {ic:'air', name:'Flugfeld Staub', r:'W', p:[-3150,4350], desc:'Verfallener Behelfsflugplatz in der Rostebene, Hangar, Schmuggler.'},
  {ic:'tower', name:'Funkturm Ostkamm', r:'O', p:[3000,-2700], desc:'Sendemast mit rotem Blinklicht, Landmarke über dem Dunkelwald.'},
  {ic:'tunnel', name:'Tunnel Ost', r:'O', p:[4980,800], desc:'Autobahn verlässt die Karte; hier entstehen und verschwinden Autos.'},
  {ic:'tunnel', name:'Tunnel West', r:'W', p:[-4980,3150], desc:'Autobahn verlässt die Karte nach Westen.'},
  {ic:'tunnel', name:'Passtunnel', r:'O', p:[2480,-4950], desc:'Tunnel nach Norden am Ende der Passstraße.'},
  {ic:'cable', name:'Seilbahn Talstation', r:'W', p:[-1800,1350], desc:'Talstation in Kronau, Gondeln im Minutentakt zur Oberstadt.'},
  {ic:'mine', name:'Steinbruch', r:'W', p:[-3250,2850], desc:'Offener Steinbruch mit Terrassen, Bagger, Flutlicht.'},
  {ic:'train', name:'Neontal Hbf', r:'O', p:[0,330], desc:'Hauptbahnhof von Neontal (am Südrand des heutigen Rasters).'},
  {ic:'junc', name:'AS Neontal-Süd', r:'O', p:[0,1480], desc:'Autobahnanschluss.'},
  {ic:'junc', name:'AS Neontal-Ost', r:'O', p:[1900,1500], desc:'Autobahnkreuz mit Kornstraße.'},
  {ic:'junc', name:'AS Kronau', r:'W', p:[-1450,1650], desc:'Autobahnanschluss am Fuß des Kronbergs.'},
  {ic:'junc', name:'AS Rostebene', r:'W', p:[-2600,3300], desc:'Abfahrt ins Ödland.'},
];

const LABELS = [
  {t:'KRONLAND', p:[-3600,-1900], s:420, c:'#a05cff', o:0.55, max:2.2, w:700},
  {t:'VELATAL', p:[3500,-1950], s:420, c:'#22e7ff', o:0.55, max:2.2, w:700},
  {t:'NEONTAL', p:[150,-130], s:240, c:'#ff2fd0', w:700},
  {t:'KRONHÖHE', p:[-3000,1450], s:240, c:'#ff2fd0', w:700},
  {t:'GRAUZINNEN', p:[-2600,-4250], s:150, c:'#9aa6c4', min:0.8},
  {t:'OSTKAMM', p:[3700,-3700], s:150, c:'#c9d2ea', min:0.8},
  {t:'KRONBERG', p:[-4250,2350], s:120, c:'#9aa6c4', min:1.2},
  {t:'HOCHEBENE', p:[-3000,-2300], s:120, c:'#9aa6c4', min:1.2},
  {t:'ROSTEBENE · ÖDLAND', p:[-3850,3500], s:130, c:'#e09a5a', min:0.8},
  {t:'SPERRZONE', p:[3950,3250], s:150, c:C.zone, min:0.8},
  {t:'KORNEBENE', p:[3200,2700], s:120, c:'#e8c070', min:1.2},
  {t:'DUNKELWALD', p:[4100,-900], s:120, c:'#7fbf8c', min:1.2},
  {t:'SCHLEIERWALD', p:[-1700,-2200], s:100, c:'#7fbf8c', min:1.6},
  {t:'VELA', p:[1150,-2700], s:110, c:C.cyan, min:1, rot:-75},
  {t:'VELA', p:[-1350,2250], s:110, c:C.cyan, min:1, rot:75},
  {t:'SILBERLAUF', p:[-2750,-2000], s:90, c:C.cyan, min:1.6, rot:40},
  {t:'A1', p:[3400,1050], s:90, c:C.highway, min:1.6},
];


// ---------- Height model (rough, only for illustration) ----------
// Height in meters above sea level. Valley at Neontal ≈ 210 m, plateau ≈ 300 m,
// Kronberg plateau ≈ 640 m, Grauzinnen ≈ 1550 m, east ridge up to ≈ 2200 m.
const sstep=(a,b,x)=>{const t=Math.max(0,Math.min(1,(x-a)/(b-a)));return t*t*(3-2*t);};
function hash2(i,j){let h=Math.imul(i,374761393)+Math.imul(j,668265263)|0;h=Math.imul(h^(h>>>13),1274126177);return((h^(h>>>16))>>>0)/4294967295;}
function vnoise(x,y){const i=Math.floor(x),j=Math.floor(y),fx=x-i,fy=y-j,u=fx*fx*(3-2*fx),v=fy*fy*(3-2*fy);
  const a=hash2(i,j),b=hash2(i+1,j),c=hash2(i,j+1),d=hash2(i+1,j+1);return(a+(b-a)*u+(c-a)*v+(a-b-c+d)*u*v)*2-1;}
function fbm(x,y,o=4){let s=0,a=0.5,n=0;for(let k=0;k<o;k++){s+=vnoise(x,y)*a;n+=a;x=x*2.03+17.1;y=y*2.03-9.7;a*=0.5;}return s/n;}
const gauss=(x,z,cx,cz,r)=>Math.exp(-((x-cx)**2+(z-cz)**2)/(r*r));
function sampleLine(pts,lv,step){const out=[],n=pts.length,g=i=>pts[Math.max(0,Math.min(n-1,i))];
  for(let i=0;i<n-1;i++){const a=g(i-1),b=g(i),c=g(i+1),e=g(i+2),k=Math.max(2,Math.ceil(Math.hypot(c[0]-b[0],c[1]-b[1])/step));
    for(let j=0;j<k;j++){const t=j/k,t2=t*t,t3=t2*t,cr=q=>0.5*(2*b[q]+(-a[q]+c[q])*t+(2*a[q]-5*b[q]+4*c[q]-e[q])*t2+(-a[q]+3*b[q]-3*c[q]+e[q])*t3);
      out.push([cr(0),cr(1),lv[i]+(lv[i+1]-lv[i])*t]);}}
  const l=pts[n-1];out.push([l[0],l[1],lv[n-1]]);return out;}
function segDist(px,pz,pts){let best=1e12;for(let i=0;i<pts.length-1;i++){const[ax,az]=pts[i],[bx,bz]=pts[i+1],dx=bx-ax,dz=bz-az;
  const t=Math.max(0,Math.min(1,((px-ax)*dx+(pz-az)*dz)/(dx*dx+dz*dz)));const d=(px-ax-t*dx)**2+(pz-az-t*dz)**2;if(d<best)best=d;}return Math.sqrt(best);}
function inPoly(x,z,p){let c=false;for(let i=0,j=p.length-1;i<p.length;j=i++){const[xi,zi]=p[i],[xj,zj]=p[j];if((zi>z)!==(zj>z)&&x<(xj-xi)*(z-zi)/(zj-zi)+xi)c=!c;}return c;}
const RIDGES=[
  {pts:[[-5200,-4200],[-3800,-4500],[-2400,-4750],[-800,-4800],[300,-5100]],peak:950,w:1500},
  {pts:[[-5200,-3000],[-4300,-3400],[-3500,-3900]],peak:480,w:900},
  {pts:[[1700,-5100],[2600,-4600],[3600,-4300],[5200,-4000]],peak:1250,w:1700},
  {pts:[[3600,-4300],[3900,-3200],[4600,-2600]],peak:480,w:900},
  {pts:[[2400,-3200],[3200,-2700]],peak:240,w:700},
  {pts:[[-5200,-1600],[-5000,-300],[-5150,900]],peak:380,w:650},
];
const HOCHEBENE=[[-5000,-2400],[-4300,-2650],[-3700,-3150],[-3000,-3400],[-2400,-3050],[-2050,-2500],[-1850,-1800],[-1800,-1150],[-1950,-500],[-2300,-100],[-2700,250],[-3300,350],[-4200,450],[-5000,500]];
const MESAS=[[-4400,3500,320],[-3300,4700,260],[-2250,4550,200],[-4700,4400,230],[-3800,3200,150]];
const CREEKS=[
  {name:'Mühlbach', r:'O', desc:'Bergbach vom Ostkamm, treibt die alte Mühle im Dorf Mühlbach an.', pts:[[2300,-3600],[1900,-3000],[1500,-2500],[1250,-2300],[850,-2200]], lv:[800,560,420,390,370]},
  {name:'Kornbach', r:'O', desc:'Bach durch die Kornebene, Bewässerung der Felder, mündet bei Steinfurt in die Vela.', pts:[[4900,2300],[4000,2450],[3200,2650],[2500,3250],[1600,3600],[600,3700],[-500,3500],[-1350,3700]], lv:[245,215,195,180,170,162,156,150]},
  {name:'Wildbach', r:'W', desc:'Kommt vom Westkamm, füllt den Birkensee und fließt in den Silberlauf.', pts:[[-4800,-2800],[-4400,-1800],[-3950,-1100],[-3300,-1300],[-2700,-1500],[-2280,-1560]], lv:[700,420,330,320,310,298]},
];
const RIV=[
  {s:sampleLine(VELA,[880,700,520,400,300,250,225,215,210,207,205,200,190,180,170,155,140,120],40),w:75,a:0.04,b:0.0004},
  {s:sampleLine(SILBER,[1100,800,420,300,295,290,210,205,203,200],40),w:40,a:0.05,b:0.0006},
  ...CREEKS.map(c=>({s:sampleLine(c.pts,c.lv,40),w:16,a:0.07,b:0.0009,creek:true})),
];
const LAKE_LV={Bergsee:885,Fallsee:205,Birkensee:330,Spiegelsee:228,'Kühlsee':170,Kronbecken:634,Moorsee:262};
const LAKE_POLY=LAKES.map(L=>({p:blob(L.c[0],L.c[1],L.rx,11,L.seed,0.18,L.ry),lv:LAKE_LV[L.name],bb:[L.c[0]-L.rx*1.3,L.c[1]-L.ry*1.3,L.c[0]+L.rx*1.3,L.c[1]+L.ry*1.3]}));
const SALT=LAND.find(l=>l.k==='salt').pts;
// Soft minimum/maximum functions: no kinks at shores and valley edges.
const smin=(a,b,k)=>{const t=Math.max(k-Math.abs(a-b),0)/k;return Math.min(a,b)-t*t*k*0.25;};
// Ridge noise: crests, soft valleys; lower octaves dampen higher ones (like erosion).
// Soft absolute value instead of abs: ridges are slightly rounded instead of razor-sharp.
function ridged(x,y,o){let s=0,a=0.5,w=1,n=0;for(let k=0;k<o;k++){const q=vnoise(x,y);let v=1-Math.sqrt(q*q+0.012);v*=v*w;w=Math.min(1,v*1.8);s+=v*a;n+=a;x=x*2.03+17.1;y=y*2.03-9.7;a*=0.5;}return s/n;}
// Warped terrain: coordinates are shifted by noise so nothing looks round or straight.
function warp(x,z,s,f){return[x+fbm(x/s+3.1,z/s-1.7,3)*s*f,z+fbm(x/s-5.2,z/s+2.9,3)*s*f];}
// Distance to the edge of a polygon, negative inside.
function polyDist(x,z,p){const d=segDist(x,z,[...p,p[0]]);return inPoly(x,z,p)?-d:d;}
function H(x,z,noCreek){
  const[wx,wz]=warp(x,z,1400,0.45);
  // Base shape: rises slowly away from the Vela (everything drains to the river), gently undulating
  let vb2=1e12,ws=0,wl=0;for(const q of RIV[0].s){const dq=(x-q[0])**2+(z-q[1])**2;if(dq<vb2)vb2=dq;const w=1/((dq+4e4)**2);ws+=w;wl+=w*q[2];}const vlv=wl/ws;
  let amp=55*(1-0.6*gauss(x,z,3000,2300,1700))*(1+0.9*gauss(x,z,4000,-900,1600))*(1-0.45*gauss(x,z,-3400,4000,1600));
  let h=vlv+8+Math.sqrt(vb2)*0.025+fbm(wx/2200,wz/2200)*amp+fbm(wx/650,wz/650,3)*9+fbm(x/170,z/170,2)*2.5;
  // Plateau with a ragged steep edge to the Vela valley (at Schleierfall the edge stays where it is)
  const fray=fbm(x/380,z/380,3)*90*(1-gauss(x,z,-1850,-1250,350));
  const sd=polyDist(x,z,HOCHEBENE)*-1+fray;
  const s=sstep(-110,110,sd);if(s>0){const top=300+fbm(wx/1500,wz/1500)*28+fbm(x/450,z/450,2)*6;h=h*(1-s)+Math.max(h,top)*s;}
  // Mountain ridges: ridge noise with side valleys, fading out into foothills
  for(const R of RIDGES){const dd=segDist(wx,wz,R.pts);if(dd<R.w*2.2){const e=Math.exp(-((dd/R.w)**2)*1.7),foot=Math.exp(-2.6*dd/R.w);
    const rg=ridged(wx/1300,wz/1300,5),fine=ridged(x/380,z/380,3);h+=R.peak*(0.55*e+0.3*foot)*(0.3+1.35*rg+0.25*fine*e);}}
  if(h>1950)h=1950+(h-1950)*0.6; // Compress peaks: the east ridge stays at ≈2200 m
  // Kronberg: steep single mountain with a plateau, flanks furrowed by gullies
  const rk=Math.hypot(x+3000,z-1450)+fbm(x/700,z/700)*150+fbm(x/220,z/220,2)*40;
  const sh=Math.pow(sstep(1950,870,rk),1.15);if(sh>0){const gully=sh*(1-sh)*4*(ridged(x/260,z/260,3)-0.5)*40;h=Math.max(h,h+(640+fbm(x/300,z/300,2)*8-h)*sh)+gully;}
  // Rost plain: flat basin, furrowed, with stepped mesas and debris cones
  const wb=gauss(x,z,-3500,4000,1800);h+=wb*(-30+20*(1-Math.abs(fbm(x/380,z/380,3))));
  for(const[mx,mz,mr]of MESAS){const dm=Math.hypot(x-mx,z-mz)+fbm(x/90,z/90,3)*mr*0.22;if(dm<mr*1.7){
    h+=46*sstep(mr*1.02,mr*0.74,dm)+16*sstep(mr*0.7,mr*0.5,dm)+14*sstep(mr*1.8,mr*0.9,dm)**1.5;}}
  // Heutiges Raster bleibt eben
  const m=sstep(1000,520,Math.max(Math.abs(x),Math.abs(z)));h=h*(1-m)+212*m;
  // Lake basins in front of the rivers: wide hollow where the land is higher, gentle shore sill where it is lower.
  // This way no water hangs above the ground; the rivers then cut their outflows through the sill.
  const dam=gauss(x,z,880,-4380,160); // at the dam the wall holds the water
  for(const L of LAKE_POLY){const cx=(L.bb[0]+L.bb[2])/2,cz=(L.bb[1]+L.bb[3])/2,r=(L.bb[2]-L.bb[0]+L.bb[3]-L.bb[1])/5.2;
    const g=gauss(x,z,cx,cz,r*2.6)*(1-gauss(x,z,-1850,-1250,420));if(g>0.01&&h>L.lv+12)h-=(h-L.lv-12)*g*0.85;
    const d=polyDist(x,z,L.p);if(d<600){const rim=L.lv+2+Math.max(0,d)*0.035,w=sstep(600,0,d)*(1-dam);if(rim>h)h+=(rim-h)*w;}}
  // Rivers and streams: flat floodplain, then softly rising, irregular valley flanks
  const flows=[]; // [distance, level, half width] per river: outflows from lakes stay open
  for(const R of RIV){if(noCreek&&R.creek)continue;let best=1e12,ws=0,wl=0;for(const q of R.s){const dq=(x-q[0])**2+(z-q[1])**2;if(dq<best)best=dq;const w=1/((dq+2500)**2);ws+=w;wl+=w*q[2];}const lv=wl/ws;flows.push([Math.sqrt(best),lv,R.w*0.5]);
    const dr=Math.sqrt(best)+fbm(x/260,z/260,2)*R.w*0.35,hw=R.w*0.5,aue=R.creek?hw*0.6:R.w*1.4;
    const bed=-4*sstep(hw+16,0,dr),bank=Math.max(0,dr-hw)*R.a*0.4+Math.max(0,dr-hw-aue)*R.a*0.8+Math.max(0,dr-hw-aue)**2*R.b;
    const walls=fbm(x/420,z/420,3)*Math.min(Math.max(0,dr-hw-aue)*0.08,35);h=smin(h,lv+bed+bank+walls,R.creek?6:14);}
  // Lakes: water up to the level, flat shore banks instead of steep walls
  const cliff=1+8*gauss(x,z,-1850,-1250,380); // at Schleierfall the rock wall stays
  for(const L of LAKE_POLY){const d0=polyDist(x,z,L.p),d=d0+fbm(x/120,z/120,2)*18;
    const t=d<0?L.lv-Math.min(-d*0.12,14):L.lv+0.5+(d*0.14+d*d*0.0005)*cliff;if(t<h+30)h=smin(h,t,8);
    // Shore sill: outside the lake the ground lies above the level, except at outflows and at the falls
    if(d<260){let open=0;for(const[fd,flv,fhw]of flows)if(flv<L.lv-0.5)open=Math.max(open,sstep(fhw+110,fhw+15,fd));
      const w=sstep(260,0,Math.max(0,d))*(1-open)*(1-gauss(x,z,-1850,-1250,300)),sill=L.lv+1.5+Math.max(0,d)*0.05;if(sill>h)h+=(sill-h)*w;}
    if(d<0)h=t+(h-t)*sstep(-40,0,d);
    if(d0<0)h=Math.min(h,L.lv-0.3);} // within the lake area the ground is always under water // lake bed: flat hollow, no river cut under water
  {const d=Math.max(0,polyDist(x,z,SALT));h=smin(h,148+d*0.04+d*d*0.0008,6);}
  // The current grid (±452 m) lies exactly flat at 212 m, with an 8 m margin
  if(Math.abs(x)<=460&&Math.abs(z)<=460)h=212;
  return h;
}
// Stream levels follow the terrain: just below it and never rising downhill; in a lake the lake level applies
for(const R of RIV){if(!R.creek)continue;let prev=1e9;for(const q of R.s){prev=Math.min(prev,H(q[0],q[1],true)-10);
  for(const L of LAKE_POLY)if(inPoly(q[0],q[1],L.p)&&prev<L.lv)prev=L.lv;q[2]=prev;}}

if(typeof module!=='undefined')module.exports={C,KIND,REGION,VELA,SILBER,LAND,LAKES,DISTRICTS,PLACES,ROADS,POIS,LABELS,
  CREEKS,RIV,RIDGES,HOCHEBENE,MESAS,LAKE_LV,LAKE_POLY,H,blob,rectPts,area,centroid,sampleLine};
