/* eslint-disable react-hooks/refs, react-hooks/purity */
import React, { RefObject, useEffect, useLayoutEffect, useMemo, useRef, useState } from 'react';
import { ActivityIndicator, Animated, Easing, PanResponder, Pressable, StyleSheet, Text, View } from 'react-native';
import { CameraType, CameraView } from 'expo-camera';
import * as Haptics from 'expo-haptics';
import { Ionicons } from '@expo/vector-icons';
import { AspectRatio, FilmPreset, FrameOrientation, FramingState, clampFraming, effectiveRatioLabel, ratioValue } from '../presets';
import { colors, mono } from '../theme';
import { FilmLook, sourceLook } from './FilmLook';
import { LevelIndicator } from './LevelIndicator';
import { FilmAdjustments } from '../adjustments';
import { FlashMode } from './LowerToolStrip';

type Props = {
  preset: FilmPreset;
  adjustments: FilmAdjustments;
  ratio: AspectRatio;
  frameOrientation: FrameOrientation;
  dateStamp?: string;
  facing: CameraType;
  flash: FlashMode;
  live: boolean;
  checkingPermission: boolean;
  paused: boolean;
  cameraRef: RefObject<CameraView | null>;
  shutterOpacity: Animated.Value;
  onReady: () => void;
  onError: (message: string) => void;
  onPermission: () => void;
  permissionMessage: string;
  permissionLabel: string;
  busy: boolean;
  landscape?: boolean;
  framing: FramingState;
  onFramingChange: (framing: FramingState) => void;
  onResetFraming: () => void;
  onAdjustment?: (key: 'temperature' | 'exposureOffset', value: number) => void;
  onAdvancedToggle?: () => void;
  frontMirror: boolean;
  levelEnabled: boolean;
};

export function Viewfinder({
  preset, adjustments, ratio, frameOrientation, dateStamp, facing, flash,
  live, checkingPermission, paused, cameraRef, shutterOpacity,
  onReady, onError, onPermission, permissionMessage, permissionLabel, busy, landscape = false,
  framing, onFramingChange, onResetFraming, onAdjustment, onAdvancedToggle, frontMirror, levelEnabled,
}: Props) {
  const [bounds, setBounds] = useState({ width: 0, height: 0 });
  const [frameWidth] = useState(() => new Animated.Value(0));
  const [frameHeight] = useState(() => new Animated.Value(0));
  const measured = useRef(false);
  const [badgeVisible, setBadgeVisible] = useState(false);
  const [gridVisible, setGridVisible] = useState(false);
  const [quickControl, setQuickControl] = useState<'temperature' | 'exposureOffset' | null>(null);
  const [badgeOpacity] = useState(() => new Animated.Value(0));
  const fadeTimer = useRef<ReturnType<typeof setTimeout> | undefined>(undefined);
  const frameSize = useRef({ width: 1, height: 1 });
  const framingRef = useRef(framing);
  framingRef.current = framing;
  const gesture = useRef({ startZoom: 1, startDistance: 0, lastDx: 0, lastDy: 0, startTime: 0, lastTap: 0 }).current;
  const lastSurfaceTap = useRef(0);
  const showBadge = () => {
    if (fadeTimer.current) clearTimeout(fadeTimer.current);
    setBadgeVisible(true);
    Animated.timing(badgeOpacity, { toValue: 1, duration: 120, useNativeDriver: true }).start();
  };
  const fadeBadge = () => {
    if (fadeTimer.current) clearTimeout(fadeTimer.current);
    fadeTimer.current = setTimeout(() => {
      Animated.timing(badgeOpacity, { toValue: 0, duration: 220, useNativeDriver: true }).start(({ finished }) => {
        if (finished) setBadgeVisible(false);
      });
    }, 1500);
  };
  const resetFraming = () => {
    onResetFraming();
    void Haptics.selectionAsync().catch(() => {});
    if (fadeTimer.current) clearTimeout(fadeTimer.current);
    Animated.timing(badgeOpacity, { toValue: 0, duration: 160, useNativeDriver: true }).start(() => setBadgeVisible(false));
  };
  const distance = (touches: readonly { pageX: number; pageY: number }[]) => {
    if (touches.length < 2) return 0;
    const dx = touches[0].pageX - touches[1].pageX;
    const dy = touches[0].pageY - touches[1].pageY;
    return Math.max(1, Math.sqrt(dx * dx + dy * dy));
  };
  const liveRef = useRef(live);
  liveRef.current = live;
  const panResponder = useRef(PanResponder.create({
    onStartShouldSetPanResponder: (event) => liveRef.current && event.nativeEvent.touches.length >= 2,
    onMoveShouldSetPanResponder: (event) => liveRef.current && event.nativeEvent.touches.length >= 2,
    onPanResponderGrant: (event) => {
      gesture.startZoom = framingRef.current.zoom;
      gesture.startDistance = distance(event.nativeEvent.touches);
      gesture.startTime = Date.now();
    },
    onPanResponderMove: (event) => {
      const touches = event.nativeEvent.touches;
      if (touches.length < 2) {
        gesture.startDistance = 0;
        return;
      }
      const dist = distance(touches);
      if (gesture.startDistance === 0) {
        gesture.startDistance = dist;
        gesture.startZoom = framingRef.current.zoom;
        return;
      }
      const zoom = gesture.startZoom * dist / gesture.startDistance;
      const next = clampFraming({ zoom, panX: 0, panY: 0 });
      onFramingChange(next);
      showBadge();
    },
    onPanResponderRelease: () => {
      gesture.startDistance = 0;
      fadeBadge();
    },
    onPanResponderTerminate: () => {
      gesture.startDistance = 0;
      fadeBadge();
    },
  })).current;
  const isInstant = preset.hasInstantFrame;
  const stageWidth = Math.max(1, bounds.width - 16);
  const stageHeight = Math.max(1, bounds.height - (landscape ? 16 : 24));
  const [transitionVeil] = useState(() => new Animated.Value(0));
  useEffect(() => {
    if (!bounds.width || !bounds.height) return;
    const targetRatio = ratioValue(ratio, frameOrientation);
    const maxWidth = Math.max(1, stageWidth * (isInstant ? 0.84 : 1));
    const maxHeight = Math.max(1, stageHeight * (isInstant ? 0.76 : 1));
    const targetWidth = Math.min(maxWidth, maxHeight * targetRatio);
    const targetHeight = targetWidth / targetRatio;
    const shouldAnimate = measured.current;
    measured.current = true;
    if (!shouldAnimate) {
      frameWidth.setValue(targetWidth);
      frameHeight.setValue(targetHeight);
      return;
    }
    transitionVeil.setValue(0.28);
    const animation = Animated.parallel([
      Animated.timing(frameWidth, { toValue: targetWidth, duration: 220, easing: Easing.out(Easing.cubic), useNativeDriver: false }),
      Animated.timing(frameHeight, { toValue: targetHeight, duration: 220, easing: Easing.out(Easing.cubic), useNativeDriver: false }),
      Animated.timing(transitionVeil, { toValue: 0, duration: 200, easing: Easing.out(Easing.quad), useNativeDriver: true }),
    ]);
    animation.start();
    return () => animation.stop();
  }, [ratio, frameOrientation, bounds, stageWidth, stageHeight, frameWidth, frameHeight, transitionVeil, landscape, isInstant]);

  const instantSide = Math.round(Math.max(10, Math.min(26, (bounds.width || 300) * 0.064)));
  const instantBottom = Math.round(Math.max(36, Math.min(72, (bounds.height || 400) * 0.145)));

  return <View style={styles.container} onLayout={({ nativeEvent: { layout } }) => setBounds({ width: layout.width, height: layout.height })}>
    <View style={[styles.frameStage, landscape && styles.landscapeFrameStage]}>
      <View style={isInstant ? [styles.instantPaper, { paddingTop: instantSide, paddingHorizontal: instantSide, paddingBottom: instantBottom }] : undefined}>
        <Animated.View testID="viewfinder-frame" accessibilityLabel={`Viewfinder ${effectiveRatioLabel(ratio, frameOrientation)}`} style={[styles.frame, isInstant && styles.instantInnerFrame, { width: frameWidth, height: frameHeight }]} onTouchEnd={(event) => {
        if (event.target !== event.currentTarget) return;
        const now = Date.now();
        if (now - lastSurfaceTap.current < 320) resetFraming();
        lastSurfaceTap.current = now;
      }} onLayout={({ nativeEvent: { layout } }) => { frameSize.current = { width: layout.width, height: layout.height }; }} {...panResponder.panHandlers}>
        {/* Keep the underlying camera surface pinned to full stage size and centered so aspect/rotation changes crop like a mechanical curtain with zero blank flashes. */}
        <Animated.View testID="source-look" style={[styles.cameraStageSurface, { width: stageWidth, height: stageHeight }, sourceLook(preset, adjustments)]}>
          {live && !paused && <CameraView key={facing} ref={cameraRef} style={StyleSheet.absoluteFill} facing={facing} flash={flash} mode="picture" mirror={facing === 'front' && frontMirror} mute onCameraReady={onReady} onMountError={(event) => onError(event.message)} />}
        </Animated.View>
        {live && <FilmLook preset={preset} adjustments={adjustments} dateStamp={isInstant ? undefined : dateStamp} framing />}
        <Animated.View pointerEvents="none" style={[StyleSheet.absoluteFill, { backgroundColor: '#000', opacity: transitionVeil }]} />
        {levelEnabled && live && !paused && <LevelIndicator />}
        {(framing.zoom > 1.01 || gridVisible) && <Brightline zoom={framing.zoom} grid={gridVisible} size={frameSize.current} />}
        <Pressable accessibilityRole="button" accessibilityLabel="更多设置" onPress={() => { onAdvancedToggle?.(); }} style={styles.moreButton}>
          <Ionicons name="ellipsis-horizontal" size={20} color="#ffffffbb" />
        </Pressable>
        <View style={styles.viewfinderTools}>
          <Pressable accessibilityRole="button" accessibilityLabel="网格" onPress={() => setGridVisible((value) => !value)} style={styles.smallPill}><Ionicons name="grid-outline" size={16} color={gridVisible ? '#e7bd6d' : '#fff'} /></Pressable>
          <View style={styles.centerPills}>
            <Pressable onPress={() => setQuickControl((value) => value === 'temperature' ? null : 'temperature')} style={styles.smallPill}><Ionicons name="thermometer-outline" size={15} color={Math.abs(adjustments.temperature) > 0.05 ? '#e7bd6d' : '#fff'} /></Pressable>
            <Pressable onPress={() => { const lenses = [26, 35, 50, 75]; const current = Math.round(26 * framing.zoom); const next = lenses.find((value) => value > current) ?? lenses[0]; onFramingChange(clampFraming({ zoom: next / 26, panX: 0, panY: 0 })); }} style={styles.smallPill}><Text style={styles.pillText}>{Math.round(26 * framing.zoom)}</Text></Pressable>
            <Pressable onPress={() => setQuickControl((value) => value === 'exposureOffset' ? null : 'exposureOffset')} style={styles.smallPill}><Ionicons name="sunny-outline" size={15} color={Math.abs(adjustments.exposureOffset) > 0.05 ? '#e7bd6d' : '#fff'} /><Text style={styles.pillText}>{Math.abs(adjustments.exposureOffset) < 0.05 ? '0' : `${adjustments.exposureOffset > 0 ? '+' : ''}${adjustments.exposureOffset.toFixed(1)}`}</Text></Pressable>
          </View>
          <View style={styles.toolSpacer} />
        </View>
        {!live && <View style={styles.placeholder}>
          {checkingPermission
            ? <ActivityIndicator color={colors.muted} size="small" />
            : <>
              <Ionicons name="camera-outline" size={26} color={colors.muted} />
              <Text style={styles.placeholderText}>{permissionMessage}</Text>
              <Pressable accessibilityRole="button" accessibilityLabel={permissionLabel} disabled={busy} onPress={onPermission} style={({ pressed }) => [styles.permissionButton, pressed && { opacity: 0.7 }]}>
                <Text style={styles.permissionText}>{permissionLabel}</Text>
              </Pressable>
            </>}
        </View>}
        <Animated.View pointerEvents="none" style={[StyleSheet.absoluteFill, { backgroundColor: '#fffef7', opacity: shutterOpacity }]} />
        {badgeVisible && <Animated.View style={[styles.zoomBadge, { opacity: badgeOpacity }]}>
          <Pressable accessibilityRole="button" accessibilityLabel="构图倍率，轻点重置" onPress={resetFraming} style={styles.zoomPressable}>
            <Text style={styles.zoomText}>{framing.zoom.toFixed(1)}×</Text>
          </Pressable>
        </Animated.View>}
      </Animated.View>
      {isInstant && !!dateStamp && <Text style={[styles.instantDate, { left: instantSide, bottom: Math.max(8, Math.round((instantBottom - 16) / 2)) }]}>{dateStamp}</Text>}
      </View>
      {!!quickControl && <QuickSlider label={quickControl === 'temperature' ? '色温' : '曝光'} value={adjustments[quickControl]} onChange={(value) => onAdjustment?.(quickControl, value)} />}
    </View>
  </View>;
}

function Brightline({ zoom, grid, size }: { zoom: number; grid: boolean; size: { width: number; height: number } }) {
  const activeZoom = zoom > 1.01;
  const width = activeZoom ? size.width / zoom : size.width;
  const height = activeZoom ? size.height / zoom : size.height;
  const left = activeZoom ? (size.width - width) / 2 : 0;
  const top = activeZoom ? (size.height - height) / 2 : 0;
  return <View pointerEvents="none" style={StyleSheet.absoluteFill}>
    {activeZoom && <>
      <View style={[styles.dim, { left: 0, top: 0, width: size.width, height: top }]} />
      <View style={[styles.dim, { left: 0, top: top + height, width: size.width, height: Math.max(0, size.height - top - height) }]} />
      <View style={[styles.dim, { left: 0, top, width: left, height }]} />
      <View style={[styles.dim, { left: left + width, top, width: Math.max(0, size.width - left - width), height }]} />
    </>}
    <View style={[activeZoom ? styles.brightline : styles.fullGridBox, { width, height, left, top }]}>
      {grid && <><View style={[styles.gridV, { left: '33.333%' }]} /><View style={[styles.gridV, { left: '66.666%' }]} /><View style={[styles.gridH, { top: '33.333%' }]} /><View style={[styles.gridH, { top: '66.666%' }]} /></>}
    </View>
    {activeZoom && <View style={[styles.focalLabel, { left: left + width / 2 - 25, top: Math.max(4, top - 27) }]}><Text style={styles.focalText}>{Math.round(26 * zoom)}mm</Text></View>}
  </View>;
}

function QuickSlider({ label, value, onChange }: { label: string; value: number; onChange: (value: number) => void }) {
  const trackRef = useRef<React.ComponentRef<typeof View>>(null);
  const geometry = useRef({ left: 0, width: 1 });
  const latestOnChange = useRef(onChange);
  useLayoutEffect(() => { latestOnChange.current = onChange; }, [onChange]);
  const clamped = Number.isFinite(value) ? Math.max(-1, Math.min(1, value)) : 0;
  const fraction = (clamped + 1) / 2;
  const responder = useMemo(() => {
    const update = (pageX: number) => {
      const progress = Math.max(0, Math.min(1, (pageX - geometry.current.left) / geometry.current.width));
      const raw = progress * 2 - 1;
      const stepped = Math.round(raw / 0.05) * 0.05;
      latestOnChange.current(Math.max(-1, Math.min(1, Number(stepped.toFixed(2)))));
    };
    return PanResponder.create({
      onStartShouldSetPanResponder: () => true,
      onMoveShouldSetPanResponder: () => true,
      onPanResponderGrant: (event) => {
        const pageX = event.nativeEvent.pageX;
        trackRef.current?.measureInWindow((left, _top, width) => {
          geometry.current = { left, width: Math.max(1, width) };
          update(pageX);
        });
      },
      onPanResponderMove: (_event, state) => update(state.moveX),
      onPanResponderTerminationRequest: () => false,
    });
  }, []);
  const formatted = Math.abs(clamped) < 0.025 ? '0.0' : `${clamped > 0 ? '+' : ''}${clamped.toFixed(1)}`;
  return <View style={styles.quickBar}>
    <Text style={styles.quickLabel}>{label}</Text>
    <View ref={trackRef} style={styles.quickTrack} {...responder.panHandlers}>
      <View pointerEvents="none" style={styles.quickRail} />
      <View pointerEvents="none" style={[styles.quickFill, { width: `${fraction * 100}%` }]} />
      <View pointerEvents="none" style={[styles.quickThumb, { left: `${fraction * 100}%` }]} />
    </View>
    <Pressable accessibilityRole="button" accessibilityLabel={`重置${label}`} onPress={() => onChange(0)} style={styles.quickValueButton}>
      <Text style={styles.quickValue}>{formatted}</Text>
    </Pressable>
  </View>;
}

const styles = StyleSheet.create({
  container: { flex: 1, minHeight: 0 },
  frameStage: { flex: 1, alignItems: 'center', justifyContent: 'center', paddingVertical: 8 },
  landscapeFrameStage: { paddingVertical: 0 },
  frame: { borderRadius: 16, overflow: 'hidden', backgroundColor: '#000', borderWidth: 1, borderColor: '#ffffff47', alignItems: 'center', justifyContent: 'center' },
  cameraStageSurface: { position: 'absolute' },
  instantPaper: { backgroundColor: '#f5f4ef', borderRadius: 6, position: 'relative' },
  instantInnerFrame: { borderRadius: 2, borderColor: 'rgba(0,0,0,0.12)' },
  instantDate: { position: 'absolute', fontFamily: mono, fontSize: 11, color: '#8a877e', letterSpacing: 1 },
  dim: { position: 'absolute', backgroundColor: 'rgba(0,0,0,0.58)' },
  brightline: { position: 'absolute', borderWidth: 1.2, borderColor: '#fff', borderRadius: 12, overflow: 'hidden' },
  fullGridBox: { position: 'absolute', overflow: 'hidden' },
  gridV: { position: 'absolute', top: 0, bottom: 0, width: StyleSheet.hairlineWidth, backgroundColor: '#ffffff9c' },
  gridH: { position: 'absolute', left: 0, right: 0, height: StyleSheet.hairlineWidth, backgroundColor: '#ffffff9c' },
  focalLabel: { position: 'absolute', top: '8%', alignSelf: 'center', paddingHorizontal: 8, paddingVertical: 3, borderRadius: 8, backgroundColor: '#0008' },
  focalText: { color: '#fff', fontSize: 11, fontWeight: '600', fontVariant: ['tabular-nums'] },
  moreButton: { position: 'absolute', top: 8, right: 8, width: 36, height: 34, borderRadius: 17, backgroundColor: '#0007', alignItems: 'center', justifyContent: 'center' },
  viewfinderTools: { position: 'absolute', left: 8, right: 8, bottom: 8, flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between' },
  centerPills: { flexDirection: 'row', gap: 5 },
  toolSpacer: { width: 34 },
  smallPill: { minHeight: 29, minWidth: 34, paddingHorizontal: 8, borderRadius: 15, backgroundColor: '#111a', flexDirection: 'row', alignItems: 'center', justifyContent: 'center', gap: 3 },
  pillText: { color: '#fff', fontSize: 10, fontWeight: '600', fontVariant: ['tabular-nums'] },
  quickBar: { height: 42, marginHorizontal: 22, marginTop: 6, paddingHorizontal: 14, borderRadius: 20, backgroundColor: '#141414', flexDirection: 'row', alignItems: 'center', gap: 12 },
  quickLabel: { color: '#fff', fontSize: 11, width: 28 },
  quickTrack: { flex: 1, height: 28, justifyContent: 'center' },
  quickRail: { height: 3, borderRadius: 2, backgroundColor: '#333' },
  quickFill: { position: 'absolute', height: 3, borderRadius: 2, backgroundColor: '#e7bd6d' },
  quickThumb: { position: 'absolute', width: 14, height: 14, marginLeft: -7, borderRadius: 7, backgroundColor: '#fff' },
  quickValueButton: { minWidth: 36, height: 28, justifyContent: 'center', alignItems: 'flex-end' },
  quickValue: { color: '#fff', textAlign: 'right', fontSize: 11, fontVariant: ['tabular-nums'] },
  zoomBadge: { position: 'absolute', left: 10, top: 10, borderRadius: 15, overflow: 'hidden', backgroundColor: '#00000088' },
  zoomPressable: { paddingHorizontal: 11, paddingVertical: 6 },
  zoomText: { color: '#fff', fontSize: 12, fontWeight: '600', fontVariant: ['tabular-nums'] },
  placeholder: { flex: 1, alignItems: 'center', justifyContent: 'center', paddingHorizontal: 20, gap: 12 },
  placeholderText: { color: colors.muted, fontSize: 12, textAlign: 'center' },
  permissionButton: { minHeight: 36, paddingHorizontal: 18, borderRadius: 18, backgroundColor: colors.raised, alignItems: 'center', justifyContent: 'center' },
  permissionText: { color: colors.cream, fontSize: 12, fontWeight: '500' },
});
