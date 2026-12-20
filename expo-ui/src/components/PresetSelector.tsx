import React, { useEffect, useRef } from 'react';
import { Pressable, ScrollView, StyleSheet, Text } from 'react-native';
import { FilmPreset, filmStyles, presets } from '../presets';
import { colors } from '../theme';
import { CameraGlyph } from './CameraGlyph';

const cardWidth = 126;
const cardGap = 7;

export function PresetSelector({ selected, onSelect, disabled, landscape = false }: { selected: FilmPreset; onSelect: (preset: FilmPreset) => void; disabled: boolean; landscape?: boolean }) {
  const scrollRef = useRef<React.ComponentRef<typeof ScrollView>>(null);
  useEffect(() => {
    scrollRef.current?.scrollTo({ x: Math.max(0, presets.findIndex((item) => item.id === selected.id) * ((landscape ? 108 : cardWidth) + cardGap) - (landscape ? 108 : cardWidth)), animated: true });
  }, [selected.id, landscape]);
  return <ScrollView ref={scrollRef} horizontal style={[styles.strip, landscape && styles.landscapeStrip]} showsHorizontalScrollIndicator={false} contentContainerStyle={[styles.scroll, landscape && styles.landscapeScroll]}>
    {presets.map((preset) => {
      const active = selected.id === preset.id;
      const look = filmStyles[preset.id];
      return <Pressable key={preset.id} accessibilityRole="button" accessibilityLabel={`选择${preset.name}，${preset.subtitle}`} accessibilityState={{ selected: active, disabled }} disabled={disabled} onPress={() => onSelect(preset)} style={({ pressed }) => [styles.card, landscape && styles.landscapeCard, active && { borderColor: look.accent, backgroundColor: look.cardColor }, pressed && { opacity: 0.65 }]}>
        <CameraGlyph id={preset.id} />
        <Text numberOfLines={1} style={[styles.cardName, active && { color: colors.cream }]}>{preset.name}</Text>
        {!landscape && <Text numberOfLines={1} style={styles.subtitle}>{preset.subtitle}</Text>}
      </Pressable>;
    })}
  </ScrollView>;
}

const styles = StyleSheet.create({
  strip: { flexGrow: 0, height: 66 },
  landscapeStrip: { height: 48 },
  scroll: { paddingHorizontal: 20, gap: cardGap, alignItems: 'center' },
  landscapeScroll: { paddingHorizontal: 5 },
  card: { width: cardWidth, height: 58, flexDirection: 'column', gap: 1, backgroundColor: '#282c26', borderRadius: 13, borderWidth: 1, borderColor: '#363b32', alignItems: 'center', justifyContent: 'center' },
  landscapeCard: { width: 108, height: 40, flexDirection: 'row', gap: 6, borderRadius: 11 },
  cardName: { fontSize: 10, fontWeight: '600', color: colors.muted },
  subtitle: { maxWidth: 112, color: colors.muted, fontSize: 8, lineHeight: 10 },
});
