.pragma library

// Ready-made color ramps for the Border FX settings widget. Each look is
// merged onto the plugin entry; CUSTOM leaves the current colors alone.
var THEMES = [
  {
    id: "custom",
    name: "CUSTOM",
    look: null
  },
  {
    id: "matrix",
    name: "MATRIX",
    look: {
      gradient: [
        "rgba(00ff41ff)",
        "rgba(00d936ee)",
        "rgba(00a32acc)",
        "rgba(005c1799)",
        "rgba(00000000)"
      ],
      gradientPositions: "0 18 42 72 100",
      colA: "rgba(00ff41ff)",
      colB: "rgba(003b00aa)",
      baseColor: "rgba(001a00cc)"
    }
  },
  {
    id: "tokyo",
    name: "TOKYO NIGHT",
    look: {
      gradient: [
        "rgba(c0caf5ff)",
        "rgba(7da6fff0)",
        "rgba(7aa2f7a0)",
        "rgba(bb9af740)",
        "rgba(1a1b2600)"
      ],
      gradientPositions: "0 10 28 60 100",
      colA: "rgba(f7ffffee)",
      colB: "rgba(0a3f4700)",
      baseColor: "rgba(292e42dd)"
    }
  },
  {
    id: "ember",
    name: "EMBER",
    look: {
      gradient: [
        "rgba(ffd166ff)",
        "rgba(ff8c42ee)",
        "rgba(ef476fcc)",
        "rgba(7a1f3d88)",
        "rgba(1a050500)"
      ],
      gradientPositions: "0 14 38 68 100",
      colA: "rgba(ffd166ff)",
      colB: "rgba(3a0505aa)",
      baseColor: "rgba(2a0707cc)"
    }
  },
  {
    id: "ice",
    name: "ICE",
    look: {
      gradient: [
        "rgba(e0ffffff)",
        "rgba(8be9fdee)",
        "rgba(3aa8f7cc)",
        "rgba(1d4f9188)",
        "rgba(02081400)"
      ],
      gradientPositions: "0 12 34 66 100",
      colA: "rgba(e0ffffff)",
      colB: "rgba(02111faa)",
      baseColor: "rgba(04121fcc)"
    }
  },
  {
    id: "synthwave",
    name: "SYNTHWAVE",
    look: {
      gradient: [
        "rgba(ff7ce5ff)",
        "rgba(c56bffee)",
        "rgba(7b5cffcc)",
        "rgba(2e1a6e88)",
        "rgba(08031200)"
      ],
      gradientPositions: "0 16 40 70 100",
      colA: "rgba(ff7ce5ff)",
      colB: "rgba(12052aaa)",
      baseColor: "rgba(160a2ecc)"
    }
  },
  {
    id: "mono",
    name: "MONO",
    look: {
      gradient: [
        "rgba(ffffffff)",
        "rgba(d0d0d0ee)",
        "rgba(8a8a8acc)",
        "rgba(3a3a3a88)",
        "rgba(00000000)"
      ],
      gradientPositions: "0 15 40 70 100",
      colA: "rgba(ffffffff)",
      colB: "rgba(101010aa)",
      baseColor: "rgba(202020cc)"
    }
  }
]

function options() {
  var out = []
  for (var i = 0; i < THEMES.length; i++)
    out.push({ value: THEMES[i].id, label: THEMES[i].name })
  return out
}

function byId(id) {
  for (var i = 0; i < THEMES.length; i++)
    if (THEMES[i].id === String(id)) return THEMES[i]
  return null
}
