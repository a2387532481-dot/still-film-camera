import React, { useState } from 'react';
import { Image, Platform, StyleSheet, Text, View, ViewStyle } from 'react-native';
import { FilmPreset, FramingState, filmStyles, clampFraming } from '../presets';
import { mono } from '../theme';
import { FilmAdjustments } from '../adjustments';

type Props = { preset: FilmPreset; adjustments: FilmAdjustments; dateStamp?: string; framing?: FramingState | boolean };

// Stable dots let slider gestures update one layer's opacity without rebuilding the texture.
const grainDots = Array.from({ length: 192 }, (_, index) => <View key={`grain-${index}`} style={{
  position: 'absolute', width: 1, height: 1,
  left: `${(index * 37.13 + 11) % 99}%`, top: `${(index * 23.17 + 7) % 99}%`,
  backgroundColor: index % 2 ? '#fff8edaa' : '#1a1e2666',
}} />);

export function sourceLook(preset: FilmPreset, adjustments: FilmAdjustments): ViewStyle {
  const baseBrightness = 2 ** adjustments.exposureOffset;
  const brightness = preset.id === 'gr3-neg'
    ? baseBrightness * (1 + 0.02 * adjustments.lutIntensity)
    : preset.id === 'lumix-l'
    ? baseBrightness * (1 + 0.01 * adjustments.lutIntensity)
    : baseBrightness;
  const contrast = preset.id === 'fuji-nc' ? 1 + 0.16 * adjustments.lutIntensity
    : preset.id === 'gr3-neg' ? 1 + 0.24 * adjustments.lutIntensity
    : preset.id === 'lumix-l' ? 1 + 0.16 * adjustments.lutIntensity
    : preset.id === 'd-classic' || preset.id === 'inst-p' ? 1 - 0.10 * adjustments.lutIntensity
    : preset.id === 'ccd-r' ? 1 + 0.08 * adjustments.lutIntensity
    : 1;
  const saturate = preset.id === 'lumix-l' ? 1 + 0.26 * adjustments.lutIntensity
    : preset.id === 'gr3-neg' ? 1 + 0.08 * adjustments.lutIntensity
    : 1;
  // RN Web 0.21 forwards filter as CSS; native accepts the structured form.
  if (Platform.OS === 'web') return { filter: `brightness(${brightness}) contrast(${contrast}) saturate(${saturate})` };
  return { filter: [
    { brightness },
    // iOS supports brightness; contrast & saturate are available on Android and web.
    ...(Platform.OS !== 'ios' && (preset.id === 'fuji-nc' || preset.id === 'gr3-neg' || preset.id === 'lumix-l')
      ? [{ contrast: 1 + 0.08 * adjustments.lutIntensity }] : []),
    ...(Platform.OS !== 'ios' && preset.id === 'lumix-l' ? [{ saturate }] : []),
  ] };
}

export function FilmLook({ preset, adjustments, dateStamp, framing = false }: Props) {
  const look = filmStyles[preset.id];
  const strength = Math.max(0, Math.min(1, adjustments.lutIntensity));
  return (
    <View pointerEvents="none" style={StyleSheet.absoluteFill}>
      <View testID="film-shadow" style={[StyleSheet.absoluteFill, { backgroundColor: look.shadow, opacity: look.shadowOpacity * strength }]} />
      <View testID="film-tint" style={[StyleSheet.absoluteFill, { backgroundColor: look.tint, opacity: look.tintOpacity * strength }]} />
      <View testID="film-highlight" style={[StyleSheet.absoluteFill, { backgroundColor: look.highlight, opacity: look.highlightOpacity * 0.65 * strength }]} />
      {look.leak && <View testID="film-light-leak" style={[styles.lightLeak, { opacity: 0.72 * strength }]} />}
      <View testID="temperature-tint" style={[StyleSheet.absoluteFill, { backgroundColor: adjustments.temperature >= 0 ? '#ff9b38' : '#4a9fff', opacity: Math.abs(adjustments.temperature) * 0.24 }]} />
      <View testID="film-vignette" style={[styles.vignette, { opacity: adjustments.vignetteStrength * (0.72 + strength * 0.28) }]} />
      <View testID="film-grain" style={[StyleSheet.absoluteFill, { opacity: adjustments.grainIntensity * (preset.id === '135-half' ? 3.2 : 2) }]}>
        {grainDots}
      </View>
      {framing && <>
        <View style={[styles.corner, styles.topLeft]} />
        <View style={[styles.corner, styles.topRight]} />
        <View style={[styles.corner, styles.bottomLeft]} />
        <View style={[styles.corner, styles.bottomRight]} />
      </>}
      {!!dateStamp && <Text style={styles.date}>{dateStamp}</Text>}
    </View>
  );
}

export function FilmPhoto({ uri, preset, adjustments, dateStamp, framing }: Props & { uri: string }) {
  const safeFraming = framing && typeof framing !== 'boolean' ? clampFraming(framing) : undefined;
  const [size, setSize] = useState({ width: 0, height: 0 });
  return <View style={styles.photo} onLayout={({ nativeEvent: { layout } }) => setSize({ width: layout.width, height: layout.height })}>
    <View testID="source-look" style={[StyleSheet.absoluteFill, sourceLook(preset, adjustments), safeFraming && {
      transform: [{ translateX: safeFraming.panX * size.width }, { translateY: safeFraming.panY * size.height }, { scale: safeFraming.zoom }],
    }]}>
      <Image source={{ uri }} resizeMode="cover" style={[StyleSheet.absoluteFill, { width: '100%', height: '100%' }]} />
    </View>
    <FilmLook preset={preset} adjustments={adjustments} dateStamp={dateStamp} />
  </View>;
}

const styles = StyleSheet.create({
  photo: { flex: 1, overflow: 'hidden', backgroundColor: '#111311' },
  vignette: { position: 'absolute', top: 0, bottom: 0, left: 0, right: 0, boxShadow: 'inset 0px 0px 44px 12px #080b10cc' },
  lightLeak: { position: 'absolute', top: 0, bottom: 0, left: 0, right: 0, boxShadow: 'inset 38px 0px 54px -6px #ff4a18aa' },
  corner: { position: 'absolute', width: 16, height: 16, borderColor: '#f1edda99' },
  topLeft: { top: 15, left: 15, borderTopWidth: 1, borderLeftWidth: 1 },
  topRight: { top: 15, right: 15, borderTopWidth: 1, borderRightWidth: 1 },
  bottomLeft: { bottom: 15, left: 15, borderBottomWidth: 1, borderLeftWidth: 1 },
  bottomRight: { bottom: 15, right: 15, borderBottomWidth: 1, borderRightWidth: 1 },
  date: { position: 'absolute', bottom: 22, right: 22, color: '#ffaf64', fontFamily: mono, fontWeight: '600', fontSize: 12, letterSpacing: 1.2, textShadowColor: '#6a2608', textShadowRadius: 4, textShadowOffset: { width: 0, height: 1 } },
});
