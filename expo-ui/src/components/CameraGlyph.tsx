import React from 'react';
import { StyleSheet, View } from 'react-native';
import { filmStyles } from '../presets';

export function CameraGlyph({ id }: { id: string }) {
  const accent = filmStyles[id].accent;
  return <View accessible={false} style={[styles.body, { borderColor: accent }]}>
    <View style={[styles.top, { backgroundColor: accent }]} />
    <View style={[styles.lens, { borderColor: accent }]} />
    <View style={[styles.flash, { backgroundColor: accent }]} />
  </View>;
}

const styles = StyleSheet.create({
  body: { width: 25, height: 18, borderRadius: 4, borderWidth: 1 },
  top: { position: 'absolute', top: -4, left: 4, width: 8, height: 3, borderTopLeftRadius: 2, borderTopRightRadius: 2 },
  lens: { position: 'absolute', left: 7, top: 3, width: 10, height: 10, borderRadius: 5, borderWidth: 1 },
  flash: { position: 'absolute', top: 3, right: 3, width: 2, height: 2, borderRadius: 1 },
});
