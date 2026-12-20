import React, { useEffect, useRef } from 'react';
import { Pressable, ScrollView, StyleSheet, Text } from 'react-native';
import { FilmPreset, filmStyles, presets } from '../presets';
import { colors } from '../theme';
import { CameraGlyph } from './CameraGlyph';

const cardWidth = 112;
const cardGap = 8;

export function PresetSelector({ selected, onSelect, disabled }: { selected: FilmPreset; onSelect: (preset: FilmPreset) => void; disabled: boolean }) {
  const scrollRef = useRef<React.ComponentRef<typeof ScrollView>>(null);
  useEffect(() => {
    scrollRef.current?.scrollTo({ x: Math.max(0, presets.findIndex((item) => item.id === selected.id) * (cardWidth + cardGap) - cardWidth), animated: true });
  }, [selected.id]);
  return <ScrollView ref={scrollRef} horizontal style={styles.strip} showsHorizontalScrollIndicator={false} contentContainerStyle={styles.scroll}>
    {presets.map((preset) => {
      const active = selected.id === preset.id;
      const look = filmStyles[preset.id];
      return <Pressable key={preset.id} accessibilityRole="button" accessibilityLabel={`Select ${preset.name}`} accessibilityState={{ selected: active, disabled }} disabled={disabled} onPress={() => onSelect(preset)} style={({ pressed }) => [styles.card, active && { borderColor: look.accent, backgroundColor: look.cardColor }, pressed && { opacity: 0.65 }]}>
        <CameraGlyph id={preset.id} />
        <Text style={[styles.cardName, active && { color: colors.cream }]}>{preset.name}</Text>
      </Pressable>;
    })}
  </ScrollView>;
}

const styles = StyleSheet.create({
  strip: { flexGrow: 0, height: 58 },
  scroll: { paddingHorizontal: 22, gap: cardGap, alignItems: 'center' },
  card: { width: cardWidth, height: 52, flexDirection: 'row', gap: 8, backgroundColor: '#282c26', borderRadius: 16, borderWidth: 1, borderColor: '#363b32', alignItems: 'center', justifyContent: 'center' },
  cardName: { fontSize: 11, fontWeight: '600', color: colors.muted },
});
