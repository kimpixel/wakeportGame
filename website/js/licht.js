// Licht je Szenario (ids wie Weather.SCENARIOS im Spiel). Gilt für jeden Park, der das Szenario anbietet.
// oben/horizont = Himmel, tief/hell = Wasser, sonne = Farbe, staerke/himmel = Sonne bzw. Himmelslicht,
// richtung = Sonne [x, y, z], dunst = Nebeldichte, laub = Tönung des Waldes; dazu regen, bogen (Regenbogen), streifen
// (Kondensstreifen), sterne, schnee (weißer Wald), je 0..1
export const LICHT = {
  earlybird:    {oben: '#9fb6c4', horizont: '#e6e4da', tief: '#31454a', hell: '#7b9392', sonne: '#ffe3bd', staerke: 1.5, himmel: 1.7, richtung: [-.7, .32, -.6], dunst: .0052, laub: '#c9d2c4'},
  hochsommer:   {oben: '#2f8fdc', horizont: '#c6e8f6', tief: '#0b6a78', hell: '#27a5a8', sonne: '#fff6e2', staerke: 3.0, himmel: 1.6, richtung: [.45, .85, .2], dunst: .0011, laub: '#ffffff'},
  kondens:      {oben: '#2a74c9', horizont: '#b9daf2', tief: '#0b3d74', hell: '#2a72ad', sonne: '#fff3dc', staerke: 2.8, himmel: 1.5, richtung: [.7, .65, .3], dunst: .0011, laub: '#ffffff', streifen: 1},
  gewitter:     {oben: '#1b2a33', horizont: '#5f7a7c', tief: '#04262b', hell: '#12494d', sonne: '#a9c4cc', staerke: .7, himmel: .9, richtung: [.3, .8, .4], dunst: .0040, laub: '#8fa59a', regen: 1},
  regen:        {oben: '#6f7f86', horizont: '#aab6b6', tief: '#1d3233', hell: '#4a6362', sonne: '#d5dedd', staerke: .8, himmel: 1.5, richtung: [.2, .9, .2], dunst: .0046, laub: '#a9b8ac', regen: .55},
  strahlen:     {oben: '#4d86b8', horizont: '#d3e3e2', tief: '#0b4a46', hell: '#2f847a', sonne: '#fff0cc', staerke: 2.5, himmel: 1.4, richtung: [-.6, .6, -.4], dunst: .0021, laub: '#f0f4e4'},
  regenbogen:   {oben: '#5d92b4', horizont: '#f0dcc0', tief: '#0b4c58', hell: '#358590', sonne: '#ffd9a0', staerke: 2.4, himmel: 1.4, richtung: [.2, .3, .9], dunst: .0015, laub: '#f6efd8', bogen: 1},
  afterhour:    {oben: '#5a86ae', horizont: '#ffcf9a', tief: '#173e46', hell: '#6a7f78', sonne: '#ffb463', staerke: 3.0, himmel: 1.2, richtung: [.25, .24, .9], dunst: .0015, laub: '#f4eedd'},
  baumschatten: {oben: '#6b93ae', horizont: '#f7dfb2', tief: '#123328', hell: '#4c7560', sonne: '#ffc47a', staerke: 2.2, himmel: 1.0, richtung: [.75, .2, .6], dunst: .0017, laub: '#e9dfb4'},
  blauestunde:  {oben: '#1d2c66', horizont: '#8f86b0', tief: '#121d49', hell: '#3b4f86', sonne: '#8fa0e8', staerke: .9, himmel: 1.35, richtung: [.2, .4, .8], dunst: .0020, laub: '#8f9cc4', sterne: .35},
  nacht:        {oben: '#050b1c', horizont: '#27324c', tief: '#030815', hell: '#122444', sonne: '#a8bde8', staerke: .8, himmel: 1.1, richtung: [-.4, .7, .3], dunst: .0020, laub: '#7e8fb4', sterne: 1},
  oktober:      {oben: '#5b8fbb', horizont: '#f0e2c4', tief: '#28301e', hell: '#6c6f45', sonne: '#ffd18a', staerke: 2.6, himmel: 1.3, richtung: [.5, .4, .6], dunst: .0019, laub: '#ffb35e'},
  // versteckte Szenarien: neben dem Video kommen die Farben ohnehin aus dem Film
  lava:         {oben: '#1a0f0e', horizont: '#7a3a22', tief: '#1c0804', hell: '#8a2a0c', sonne: '#ff9a5a', staerke: 1.0, himmel: 1.0, richtung: [.5, .4, .6], dunst: .0032, laub: '#6a5148'},
  schoko:       {oben: '#5b9bd0', horizont: '#f6dfe2', tief: '#2a140a', hell: '#6b4024', sonne: '#fff0d8', staerke: 2.4, himmel: 1.5, richtung: [.5, .6, .4], dunst: .0014, laub: '#ffc4dc'},
  weltraum:     {oben: '#04040f', horizont: '#1f1d3d', tief: '#05050f', hell: '#1a1a3a', sonne: '#cfd6ff', staerke: 1.4, himmel: .9, richtung: [-.4, .6, .4], dunst: .0012, laub: '#8b8fc0', sterne: 1},
  nikolaus:     {oben: '#8b9cab', horizont: '#dfe6ea', tief: '#283d4b', hell: '#6b8494', sonne: '#fff3e6', staerke: 1.2, himmel: 2.1, richtung: [.4, .4, .5], dunst: .0040, laub: '#e9f0f6', schnee: 1},
};
