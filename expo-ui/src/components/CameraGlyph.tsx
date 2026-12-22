import React from 'react';
import { StyleSheet, View } from 'react-native';

const finishes: Record<string, { body: string; top: string; leather: string }> = {
  cpm35: { body: '#343638', top: '#b9bdc0', leather: '#242628' },
  'fuji-nc': { body: '#aeb4b7', top: '#e0e2df', leather: '#34383a' },
  'd-classic': { body: '#8c6a50', top: '#b99264', leather: '#614738' },
  'ccd-r': { body: '#788187', top: '#d4d8d8', leather: '#4b5154' },
  '135-half': { body: '#777b55', top: '#a8aa82', leather: '#454a35' },
};

export function CameraGlyph({ id }: { id: string }) {
  const finish = finishes[id] ?? finishes.cpm35;
  return <View accessible={false} style={[styles.body, { backgroundColor: finish.leather, borderColor: finish.top }]}>
    <View style={[styles.topPlate, { backgroundColor: finish.top }]} />
    <View style={[styles.hump, { backgroundColor: finish.body }]} />
    <View style={styles.viewfinder}><View style={styles.viewfinderGlass} /></View>
    <View style={styles.flash} />
    <View style={[styles.lensOuter, { borderColor: finish.top }]}>
      <View style={styles.lensMiddle}><View style={styles.glass}><View style={styles.reflection} /></View></View>
    </View>
    <View style={styles.redDot} />
    <View style={styles.grip} />
  </View>;
}

const styles = StyleSheet.create({
  body: { width: 52, height: 34, borderRadius: 6, borderWidth: 1.2, overflow: 'hidden' },
  topPlate: { position: 'absolute', top: 0, left: 0, right: 0, height: 7 },
  hump: { position: 'absolute', top: 3, left: 13, width: 18, height: 9, borderTopLeftRadius: 4, borderTopRightRadius: 4, borderWidth: 1, borderColor: '#ffffff55' },
  viewfinder: { position: 'absolute', top: 9, left: 5, width: 9, height: 6, borderRadius: 1, backgroundColor: '#16191b', borderWidth: 1, borderColor: '#c4c7c5' },
  viewfinderGlass: { flex: 1, margin: 1, backgroundColor: '#465c63' },
  flash: { position: 'absolute', top: 10, right: 8, width: 5, height: 4, borderRadius: 1, backgroundColor: '#e3d8b5' },
  lensOuter: { position: 'absolute', left: 18, top: 8, width: 23, height: 23, borderRadius: 12, borderWidth: 2, backgroundColor: '#24282a', alignItems: 'center', justifyContent: 'center' },
  lensMiddle: { width: 17, height: 17, borderRadius: 9, borderWidth: 1.5, borderColor: '#747d80', backgroundColor: '#111416', alignItems: 'center', justifyContent: 'center' },
  glass: { width: 10, height: 10, borderRadius: 5, overflow: 'hidden', backgroundColor: '#253a43', borderWidth: 1, borderColor: '#71858b' },
  reflection: { position: 'absolute', top: 1, left: 1, width: 4, height: 2, borderRadius: 2, backgroundColor: '#c8e7e8aa', transform: [{ rotate: '-28deg' }] },
  redDot: { position: 'absolute', top: 13, right: 5, width: 3, height: 3, borderRadius: 2, backgroundColor: '#dc5140' },
  grip: { position: 'absolute', left: 1, top: 12, bottom: 2, width: 2, backgroundColor: '#ffffff18' },
});
