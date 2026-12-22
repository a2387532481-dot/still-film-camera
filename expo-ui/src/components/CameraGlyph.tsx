import React from 'react';
import { StyleSheet, View } from 'react-native';

export function CameraGlyph({ id }: { id: string }) {
  switch (id) {
    case 'fuji-nc':
      return <View accessible={false} style={styles.wrap}>
        <View style={styles.fujiDial} />
        <View style={styles.fujiShutterDot} />
        <View style={[styles.body, styles.fujiBody]}>
          <View style={[styles.topPlate, { backgroundColor: '#dcdede', height: 8 }]} />
          <View style={styles.fujiRibs}><View style={styles.rib} /><View style={styles.rib} /><View style={styles.rib} /></View>
          <View style={styles.vfRight} />
          <Lens left={20} top={10} size={20} ring="#e0e2e2" glass="#2e555b" />
        </View>
      </View>;
    case 'd-classic':
      return <View accessible={false} style={styles.wrap}>
        <View style={[styles.body, styles.dClassicBody]}>
          <View style={[styles.topPlate, { backgroundColor: '#c29966', height: 8 }]} />
          <View style={styles.dVfMain} />
          <View style={styles.dVfSub} />
          <Lens left={15} top={11} size={19} ring="#d2ae7a" glass="#403d38" />
          <View style={styles.dDot} />
        </View>
      </View>;
    case 'ccd-r':
      return <View accessible={false} style={styles.wrap}>
        <View style={[styles.body, styles.ccdBody]}>
          <View style={styles.ccdBand} />
          <View style={styles.ccdFlash} />
          <View style={styles.ccdBezel}>
            <Lens left={2} top={2} size={13} ring="#8ac2e5" glass="#29577a" />
          </View>
        </View>
      </View>;
    case '135-half':
      return <View accessible={false} style={styles.wrap}>
        <View style={[styles.body, styles.halfBody]}>
          <View style={[styles.topPlate, { backgroundColor: '#a8ad84', height: 6 }]} />
          <View style={styles.halfDivider} />
          <View style={styles.halfBadge} />
          <Lens left={10} top={9} size={17} ring="#c2c49e" glass="#3d3528" />
        </View>
      </View>;
    case 'gr3-neg':
      return <View accessible={false} style={styles.wrap}>
        <View style={styles.grHotshoe} />
        <View style={[styles.body, styles.grBody]}>
          <View style={styles.grGrip} />
          <Lens left={18} top={6} size={21} ring="#3380f5" glass="#1c334c" />
        </View>
      </View>;
    case 'lumix-l':
      return <View accessible={false} style={styles.wrap}>
        <View style={styles.lumixHump} />
        <View style={[styles.body, styles.lumixBody]}>
          <View style={[styles.topPlate, { backgroundColor: '#bdbdbd', height: 6 }]} />
          <Lens left={17} top={8} size={20} ring="#cccccc" glass="#24454c" />
          <View style={styles.lumixRedDot} />
        </View>
      </View>;
    case 'inst-p':
      return <View accessible={false} style={styles.wrap}>
        <View style={styles.instBody}>
          <View style={styles.instSlot} />
          <View style={styles.instVf} />
          <View style={styles.instShutter} />
          <Lens left={14} top={11} size={18} ring="#d6d6d6" glass="#232e33" />
        </View>
      </View>;
    default:
      return <View accessible={false} style={styles.wrap}>
        <View style={[styles.body, styles.cpmBody]}>
          <View style={[styles.topPlate, { backgroundColor: '#c2c4c6', height: 7 }]} />
          <View style={styles.cpmFlash} />
          <View style={styles.vfRight} />
          <Lens left={17} top={9} size={20} ring="#c8c8c8" glass="#264a56" />
          <View style={styles.cpmRedDot} />
        </View>
      </View>;
  }
}

function Lens({ left, top, size, ring, glass }: { left: number; top: number; size: number; ring: string; glass: string }) {
  const inner = Math.max(8, size - 6);
  const core = Math.max(5, inner - 4);
  return <View style={[styles.lensOuter, { left, top, width: size, height: size, borderRadius: size / 2, borderColor: ring }]}>
    <View style={[styles.lensMid, { width: inner, height: inner, borderRadius: inner / 2 }]}>
      <View style={[styles.lensGlass, { width: core, height: core, borderRadius: core / 2, backgroundColor: glass }]}>
        <View style={styles.lensGlare} />
      </View>
    </View>
  </View>;
}

const styles = StyleSheet.create({
  wrap: { width: 56, height: 38, alignItems: 'center', justifyContent: 'center' },
  body: { width: 50, height: 30, borderRadius: 6, borderWidth: 1.1, overflow: 'hidden', position: 'relative' },
  topPlate: { position: 'absolute', top: 0, left: 0, right: 0 },
  vfRight: { position: 'absolute', top: 3, right: 5, width: 8, height: 5, borderRadius: 1, backgroundColor: '#1c262e' },
  lensOuter: { position: 'absolute', borderWidth: 1.8, backgroundColor: '#26282a', alignItems: 'center', justifyContent: 'center' },
  lensMid: { borderWidth: 1, borderColor: '#666b6e', backgroundColor: '#121416', alignItems: 'center', justifyContent: 'center' },
  lensGlass: { overflow: 'hidden', borderWidth: 0.6, borderColor: '#ffffff44' },
  lensGlare: { position: 'absolute', top: 1, left: 1, width: 3.5, height: 2, borderRadius: 2, backgroundColor: '#ffffff80' },

  cpmBody: { backgroundColor: '#2c2e30', borderColor: '#b8babb' },
  cpmFlash: { position: 'absolute', top: 3, left: 5, width: 7, height: 4, borderRadius: 1, backgroundColor: '#e6c78f' },
  cpmRedDot: { position: 'absolute', top: 12, right: 5, width: 3.5, height: 3.5, borderRadius: 2, backgroundColor: '#e04733' },

  fujiDial: { position: 'absolute', top: 1, left: 10, width: 7, height: 4, borderRadius: 1.5, backgroundColor: '#dfdfdf' },
  fujiShutterDot: { position: 'absolute', top: 0, left: 12, width: 3, height: 3, borderRadius: 1.5, backgroundColor: '#db4733' },
  fujiBody: { marginTop: 3, backgroundColor: '#2c2c2c', borderColor: '#dcdede' },
  fujiRibs: { position: 'absolute', left: 5, top: 12, bottom: 4, flexDirection: 'row', gap: 2 },
  rib: { width: 1.3, height: '100%', backgroundColor: '#4c4c4c', borderRadius: 1 },

  dClassicBody: { width: 44, height: 31, borderRadius: 4, backgroundColor: '#6b4a33', borderColor: '#c79c66' },
  dVfMain: { position: 'absolute', top: 2, left: 5, width: 6, height: 4.5, borderRadius: 1, backgroundColor: '#242424' },
  dVfSub: { position: 'absolute', top: 2.5, left: 14, width: 4, height: 3.5, borderRadius: 1, backgroundColor: '#242424' },
  dDot: { position: 'absolute', right: 4, top: 13, width: 4.5, height: 4.5, borderRadius: 2.5, backgroundColor: '#d9b880' },

  ccdBody: { height: 24, borderRadius: 5, backgroundColor: '#a8b5bf', borderColor: '#e5e5e5' },
  ccdBand: { position: 'absolute', left: 0, right: 0, top: 8, height: 8, backgroundColor: '#808c96' },
  ccdFlash: { position: 'absolute', top: 3, right: 4, width: 5.5, height: 5.5, borderRadius: 3, backgroundColor: '#f5f0d6' },
  ccdBezel: { position: 'absolute', left: 16, top: 3, width: 17, height: 17, borderRadius: 3, backgroundColor: '#363636', borderWidth: 1.1, borderColor: '#e0e0e0' },

  halfBody: { width: 54, height: 26, borderRadius: 4, backgroundColor: '#575e40', borderColor: '#abad84' },
  halfDivider: { position: 'absolute', left: 34, top: 7, bottom: 2, width: 1.2, backgroundColor: '#e0dbb8cc' },
  halfBadge: { position: 'absolute', right: 5, top: 11, width: 8, height: 5, borderRadius: 1.5, backgroundColor: '#e57033' },

  grHotshoe: { position: 'absolute', top: 2, width: 12, height: 3.5, borderRadius: 1, backgroundColor: '#424242' },
  grBody: { marginTop: 3, height: 28, borderRadius: 4.5, backgroundColor: '#212429', borderColor: '#575757' },
  grGrip: { position: 'absolute', left: 3, top: 4, bottom: 4, width: 6, borderRadius: 2, backgroundColor: '#333333' },

  lumixHump: { position: 'absolute', top: 1, width: 20, height: 8, borderRadius: 4, backgroundColor: '#333333', borderWidth: 1, borderColor: '#b8b8b8' },
  lumixBody: { marginTop: 4, height: 28, borderRadius: 6.5, backgroundColor: '#24262b', borderColor: '#adadad' },
  lumixRedDot: { position: 'absolute', right: 6, top: 11, width: 4, height: 4, borderRadius: 2, backgroundColor: '#e02e2e' },

  instBody: { width: 36, height: 34, borderRadius: 8.5, backgroundColor: '#f5f2eb', borderWidth: 1.1, borderColor: '#c7c7c7', overflow: 'hidden', position: 'relative' },
  instSlot: { position: 'absolute', top: 3.5, left: 7, right: 7, height: 2.2, borderRadius: 1, backgroundColor: '#333333' },
  instVf: { position: 'absolute', top: 8, right: 4, width: 5, height: 4.5, borderRadius: 1.5, backgroundColor: '#404040' },
  instShutter: { position: 'absolute', top: 15, left: 3.5, width: 5, height: 5, borderRadius: 2.5, backgroundColor: '#e55738' },
});
