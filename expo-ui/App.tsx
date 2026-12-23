import React, { useRef, useState } from 'react';
import {
  ActivityIndicator, Animated, AppState, Linking, Platform, Pressable,
  StyleSheet, Text, useWindowDimensions, View,
} from 'react-native';
import { CameraType, CameraView, useCameraPermissions } from 'expo-camera';
import * as Haptics from 'expo-haptics';
import * as ImageManipulator from 'expo-image-manipulator';
import * as MediaLibrary from 'expo-media-library/legacy';
import * as Location from 'expo-location';
import { StatusBar } from 'expo-status-bar';
import { Ionicons } from '@expo/vector-icons';
import { SafeAreaProvider, SafeAreaView } from 'react-native-safe-area-context';
import { CapturedFrame, FilmPreset, AspectRatio, FrameOrientation, FramingState, clampFraming, formatDateStamp, framingCropRect, presets, ratios } from './src/presets';
import { colors, mono } from './src/theme';
import { LowerToolStrip, FlashMode } from './src/components/LowerToolStrip';
import { Viewfinder } from './src/components/Viewfinder';
import { CameraPickerModal } from './src/components/CameraPickerModal';
import { CameraGlyph } from './src/components/CameraGlyph';
import { PreviewModal, SaveStatus } from './src/components/PreviewModal';
import { FilmPhoto } from './src/components/FilmLook';
import { defaultAdjustments, FilmAdjustments } from './src/adjustments';
import { AdjustmentPanel } from './src/components/AdjustmentPanel';

const selectionHaptic = () => { void Haptics.selectionAsync().catch(() => {}); };
const useNativeAnimations = Platform.OS !== 'web';

function FilmCamera() {
  const [permission, requestPermission, getPermission] = useCameraPermissions();
  const [preset, setPreset] = useState(presets[0]);
  const [adjustmentsByCamera, setAdjustmentsByCamera] = useState<Record<string, FilmAdjustments>>({});
  const [adjustmentsVisible, setAdjustmentsVisible] = useState(false);
  const [pickerVisible, setPickerVisible] = useState(false);
  const [adjustmentProgress] = useState(() => new Animated.Value(0));
  const adjustments = adjustmentsByCamera[preset.id] ?? defaultAdjustments(preset);
  const { width, height } = useWindowDimensions();
  const landscape = width > height;
  const compact = !landscape && height < 700;
  const railWidth = width < 620 ? 204 : 236;
  const [ratio, setRatio] = useState<AspectRatio>('4:3');
  const [frameOrientation, setFrameOrientation] = useState<FrameOrientation>('portrait');
  const [framing, setFraming] = useState<FramingState>({ zoom: 1, panX: 0, panY: 0 });
  const [flash, setFlash] = useState<FlashMode>('auto');
  const [wantsDate, setWantsDate] = useState(true);
  const [facing, setFacing] = useState<CameraType>('back');
  const [settings, setSettings] = useState({ frontMirror: true, levelEnabled: false, locationEnabled: false, autoPresetRatio: true });
  const [latestLocation, setLatestLocation] = useState<Location.LocationObject | null>(null);
  const [cameraReady, setCameraReady] = useState(false);
  const [cameraError, setCameraError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const [requesting, setRequesting] = useState(false);
  const [previewVisible, setPreviewVisible] = useState(false);
  const [count, setCount] = useState(0);
  const [message, setMessage] = useState<string | null>(null);
  const [saveStatus, setSaveStatus] = useState<SaveStatus>('idle');
  const [active, setActive] = useState(AppState.currentState === 'active');
  const [frame, setFrame] = useState<CapturedFrame | null>(null);
  const cameraRef = useRef<CameraView>(null);
  const captureLock = useRef(false);
  const autoRequestedRef = useRef(false);
  const toastTimer = useRef<ReturnType<typeof setTimeout> | undefined>(undefined);
  const [shutterOpacity] = useState(() => new Animated.Value(0));
  const [shutterScale] = useState(() => new Animated.Value(1));
  const [thumbnailScale] = useState(() => new Animated.Value(1));
  const dateEnabled = wantsDate && preset.supportsDateStamp;
  const live = !!permission?.granted && !cameraError;
  const checkingPermission = permission === null || requesting;

  const showToast = (text: string) => {
    if (toastTimer.current) clearTimeout(toastTimer.current);
    setMessage(text);
    toastTimer.current = setTimeout(() => setMessage(null), 2800);
  };

  React.useEffect(() => () => {
    if (toastTimer.current) clearTimeout(toastTimer.current);
  }, []);

  React.useEffect(() => {
    const animation = Animated.timing(adjustmentProgress, { toValue: adjustmentsVisible ? 1 : 0, duration: 220, useNativeDriver: false });
    animation.start();
    return () => animation.stop();
  }, [adjustmentsVisible, adjustmentProgress]);

  React.useEffect(() => {
    const subscription = AppState.addEventListener('change', (state) => {
      setActive(state === 'active');
      if (state !== 'active') setCameraReady(false);
      if (state === 'active') void getPermission();
    });
    return () => subscription.remove();
  }, [getPermission]);

  React.useEffect(() => {
    if (!permission || permission.granted || !permission.canAskAgain || autoRequestedRef.current) return;
    autoRequestedRef.current = true;
    setRequesting(true);
    void requestPermission().catch(() => {}).finally(() => setRequesting(false));
  }, [permission, requestPermission]);

  const choosePreset = (next: FilmPreset) => {
    if (captureLock.current) return;
    selectionHaptic();
    setPreset(next);
    if (settings.autoPresetRatio) {
      const mappedRatio: AspectRatio = next.aspectRatio === '3:2' ? '4:3' : next.aspectRatio;
      setRatio(mappedRatio);
    }
    setPickerVisible(false);
    setMessage(null);
  };

  const enableCamera = async () => {
    if (requesting) return;
    setRequesting(true);
    selectionHaptic();
    try {
      if (permission?.granted && cameraError) {
        setCameraError(null);
        setCameraReady(false);
      } else if (permission && !permission.canAskAgain && !permission.granted) {
        if (Platform.OS === 'web') showToast('请在浏览器设置中允许相机权限');
        else await Linking.openSettings();
      } else {
        const result = await requestPermission();
        if (!result.granted) showToast('请在系统设置中允许相机权限');
      }
    } catch {
      showToast('相机暂不可用');
    } finally {
      setRequesting(false);
    }
  };

  const toggleSetting = async (key: 'frontMirror' | 'levelEnabled' | 'locationEnabled' | 'autoPresetRatio', value: boolean) => {
    if (key !== 'locationEnabled' || !value) {
      setSettings((current) => ({ ...current, [key]: value }));
      return;
    }
    try {
      const permissionResult = await Location.requestForegroundPermissionsAsync();
      if (!permissionResult.granted) {
        showToast('请在系统设置中允许定位权限');
        setSettings((current) => ({ ...current, locationEnabled: false }));
        return;
      }
      const last = await Location.getLastKnownPositionAsync();
      const current = last ?? await Location.getCurrentPositionAsync({ accuracy: Location.Accuracy.Balanced });
      setLatestLocation(current);
      setSettings((state) => ({ ...state, locationEnabled: true }));
    } catch {
      setSettings((current) => ({ ...current, locationEnabled: false }));
      showToast('请在系统设置中允许定位权限');
    }
  };

  const savePhoto = async (captured: CapturedFrame) => {
    const { uri, photoSize } = captured;
    if (!uri) return;
    if (Platform.OS === 'web') {
      showToast('网页预览无法保存到设备相册');
      return;
    }
    setSaveStatus('saving');
    try {
      const result = await MediaLibrary.requestPermissionsAsync(true);
      if (!result.granted) {
        setSaveStatus('denied');
        showToast('请在系统设置中允许相册权限');
        return;
      }
      let saveUri = uri;
      try {
        if (!photoSize) throw new Error('photo dimensions unavailable');
        const crop = framingCropRect(photoSize, captured.ratio, captured.frameOrientation, captured.framing);
        if (crop.width < 1 || crop.height < 1) throw new Error('photo too small to crop');
        const cropped = await ImageManipulator.manipulateAsync(uri, [{ crop }], { compress: 0.95, format: ImageManipulator.SaveFormat.JPEG });
        saveUri = cropped.uri;
      } catch (error) {
        console.warn('Photo crop failed; saving original', error);
      }
      await MediaLibrary.saveToLibraryAsync(saveUri);
      setSaveStatus('saved');
      if (settings.locationEnabled && latestLocation) {
        showToast('已保存到相册（含位置）');
        return;
      }
      showToast('已保存到相册');
    } catch {
      setSaveStatus('failed');
      showToast('保存失败，请检查相册权限');
    }
  };

  const takePhoto = async () => {
    if (captureLock.current || previewVisible || pickerVisible || !active || !live || !cameraReady) return;
    captureLock.current = true;
    setBusy(true);
    void Haptics.impactAsync(Haptics.ImpactFeedbackStyle.Heavy).catch(() => {});
    Animated.sequence([
      Animated.timing(shutterOpacity, { toValue: 0.95, duration: 65, useNativeDriver: useNativeAnimations }),
      Animated.timing(shutterOpacity, { toValue: 0, duration: 340, useNativeDriver: useNativeAnimations }),
    ]).start();
    try {
      const capturedAt = new Date();
      if (!cameraRef.current) throw new Error('camera-not-ready');
      const photo = await cameraRef.current.takePictureAsync({ quality: 0.9, exif: false });
      if (!photo?.uri) throw new Error('photo-not-returned');
      const number = count + 1;
      const captured: CapturedFrame = {
        uri: photo.uri,
        photoSize: { width: photo.width, height: photo.height },
        preset,
        adjustments: { ...adjustments },
        ratio,
        frameOrientation,
        framing: clampFraming(framing),
        dateStamp: dateEnabled,
        capturedAt,
        number,
      };
      setFrame(captured);
      setSaveStatus('idle');
      setCount(number);
      setMessage(null);
      void savePhoto(captured);
      Animated.sequence([
        Animated.spring(thumbnailScale, { toValue: 1.13, speed: 25, bounciness: 5, useNativeDriver: useNativeAnimations }),
        Animated.spring(thumbnailScale, { toValue: 1, speed: 20, bounciness: 4, useNativeDriver: useNativeAnimations }),
      ]).start();
    } catch {
      showToast('拍摄失败，请重试');
      void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Error).catch(() => {});
    } finally {
      captureLock.current = false;
      setBusy(false);
    }
  };

  const permissionMessage = cameraError ? '相机暂不可用' : '需要相机权限才能拍摄';
  const permissionLabel = cameraError ? '重试' : permission && !permission.canAskAgain && !permission.granted ? '前往设置' : '允许相机权限';
  const openPreview = () => {
    selectionHaptic();
    setCameraReady(false);
    setPreviewVisible(true);
  };
  const adjustmentPanel = <AdjustmentPanel landscape={landscape} cameraName={preset.name} values={adjustments} disabled={busy}
    settings={settings} onToggleSetting={(key, value) => { void toggleSetting(key, value); }}
    onChange={(key, value) => setAdjustmentsByCamera((current) => ({ ...current, [preset.id]: { ...(current[preset.id] ?? defaultAdjustments(preset)), [key]: value } }))}
    onReset={() => { selectionHaptic(); setAdjustmentsByCamera((current) => ({ ...current, [preset.id]: defaultAdjustments(preset) })); }} />;
  const lowerControls = <Animated.View testID="lower-controls" style={[styles.lowerControls, { height: adjustmentProgress.interpolate({ inputRange: [0, 1], outputRange: [50, landscape ? 202 : 232] }) }]}> 
    <Animated.View pointerEvents={adjustmentsVisible ? 'none' : 'auto'} accessibilityElementsHidden={adjustmentsVisible} importantForAccessibility={adjustmentsVisible ? 'no-hide-descendants' : 'auto'}
      style={[StyleSheet.absoluteFill, { opacity: adjustmentProgress.interpolate({ inputRange: [0, 0.4, 1], outputRange: [1, 0, 0] }) }]}>
      <LowerToolStrip ratio={ratio} frameOrientation={frameOrientation} flash={flash} dateEnabled={dateEnabled} disabled={busy || adjustmentsVisible}
        onRatio={() => { selectionHaptic(); setRatio((value) => ratios[(ratios.indexOf(value) + 1) % ratios.length]); setFraming((value) => clampFraming(value)); }}
        onRotate={() => { selectionHaptic(); setFrameOrientation((value) => value === 'portrait' ? 'landscape' : 'portrait'); setFraming((value) => clampFraming(value)); }}
        onDate={() => { selectionHaptic(); setWantsDate((value) => !value); }}
        onFlip={() => { selectionHaptic(); setCameraReady(false); setFraming({ zoom: 1, panX: 0, panY: 0 }); setFacing((value) => value === 'back' ? 'front' : 'back'); }}
        onFlash={() => { selectionHaptic(); setFlash((value) => value === 'auto' ? 'on' : value === 'on' ? 'off' : 'auto'); }} />
    </Animated.View>
    {adjustmentsVisible && <Animated.View style={{ opacity: adjustmentProgress }}>{adjustmentPanel}</Animated.View>}
  </Animated.View>;
  const shutterRow = <View testID="shutter-row" style={[styles.shutterRow, compact && styles.compactShutterRow, landscape && styles.landscapeShutterRow]}>
    <Animated.View style={[styles.shutterSlot, { transform: [{ scale: thumbnailScale }] }]}>
      <Pressable accessibilityRole="button" accessibilityLabel={count ? `打开最近拍摄的照片，第${count}张` : '打开照片预览'} disabled={busy} onPress={openPreview} style={({ pressed }) => [styles.thumbnailButton, landscape && styles.landscapeThumbnail, pressed && { opacity: 0.65 }]}>
        {frame ? <FilmPhoto uri={frame.uri} preset={frame.preset} adjustments={frame.adjustments} framing={frame.framing} /> : <View style={styles.emptyThumb}><Ionicons name="images-outline" size={20} color={colors.muted} /></View>}
        {count > 0 && <View style={styles.countBadge}><Text style={styles.countText}>{count}</Text></View>}
      </Pressable>
    </Animated.View>
    <Animated.View style={[styles.shutterSlot, { transform: [{ scale: shutterScale }] }]}>
      <Pressable accessibilityRole="button" accessibilityLabel="拍摄照片" accessibilityState={{ disabled: busy || !live || !cameraReady, busy }} disabled={busy || !live || !cameraReady} onPress={() => { void takePhoto(); }}
        onPressIn={() => Animated.spring(shutterScale, { toValue: 0.94, useNativeDriver: useNativeAnimations, speed: 35 }).start()}
        onPressOut={() => Animated.spring(shutterScale, { toValue: 1, useNativeDriver: useNativeAnimations, speed: 20 }).start()} style={[styles.shutterOuter, landscape && styles.landscapeShutterOuter, (!live || !cameraReady) && styles.shutterDisabled]}>
        <View style={styles.shutterInner}>{busy && <ActivityIndicator color="#6b705e" size="small" />}</View>
      </Pressable>
    </Animated.View>
    <View style={styles.shutterSlot}>
      <Pressable testID="active-camera" accessibilityRole="button" accessibilityLabel={`选择相机，当前${preset.name}`} aria-expanded={pickerVisible} accessibilityState={{ disabled: busy, expanded: pickerVisible }} disabled={busy}
        onPress={() => { selectionHaptic(); setPickerVisible(true); }} style={({ pressed }) => [styles.cameraButton, pressed && { opacity: 0.55 }]}>
        <CameraGlyph id={preset.id} />
        <View style={styles.cameraCaption}><Text numberOfLines={1} adjustsFontSizeToFit style={styles.cameraButtonName}>{preset.name}</Text><Ionicons name="chevron-down" size={9} color={colors.muted} /></View>
      </Pressable>
    </View>
  </View>;

  return <SafeAreaView style={styles.safe}>
    <StatusBar style="light" />
    <View style={[styles.cameraBody, landscape && { maxWidth: '100%', flexDirection: 'row' }]}>
      <View style={styles.viewfinderColumn}>
        <Viewfinder landscape={landscape} preset={preset} adjustments={adjustments} ratio={ratio} frameOrientation={frameOrientation} dateStamp={dateEnabled ? formatDateStamp(new Date()) : undefined}
          facing={facing} flash={flash} live={live} checkingPermission={checkingPermission} paused={previewVisible || !active} cameraRef={cameraRef} shutterOpacity={shutterOpacity}
          frontMirror={settings.frontMirror} levelEnabled={settings.levelEnabled}
          framing={framing} onFramingChange={setFraming} onResetFraming={() => setFraming({ zoom: 1, panX: 0, panY: 0 })}
          onAdjustment={(key, value) => {
            const clamped = Number.isFinite(value) ? Math.max(-1, Math.min(1, value)) : 0;
            setAdjustmentsByCamera((current) => ({ ...current, [preset.id]: { ...(current[preset.id] ?? defaultAdjustments(preset)), [key]: clamped } }));
          }}
          onAdvancedToggle={() => setAdjustmentsVisible((value) => !value)}
          onReady={() => setCameraReady(true)}
          onError={(error) => { setCameraError(error); setCameraReady(false); showToast('相机暂不可用'); }}
          onPermission={() => { void enableCamera(); }} permissionMessage={permissionMessage} permissionLabel={permissionLabel} busy={busy || requesting} />
      </View>
      {landscape
        ? <View style={[styles.landscapeRail, { width: railWidth }]}>
          <View style={styles.landscapeRailMiddle}>{lowerControls}</View>
          {shutterRow}
        </View>
        : <View style={[styles.dock, compact && styles.compactDock]}>
          {lowerControls}
          {shutterRow}
        </View>}
      {message && <View pointerEvents="none" style={[styles.toast, landscape && styles.landscapeToast]}><Text numberOfLines={2} accessibilityLiveRegion="polite" style={styles.toastText}>{message}</Text></View>}
    </View>
    <PreviewModal frame={frame} visible={previewVisible} saveStatus={saveStatus} onClose={() => setPreviewVisible(false)} onSave={() => { if (frame) void savePhoto(frame); }} />
    <CameraPickerModal visible={pickerVisible} selected={preset} onSelect={choosePreset} onClose={() => setPickerVisible(false)} />
  </SafeAreaView>;
}

export default function App() {
  return <SafeAreaProvider><FilmCamera /></SafeAreaProvider>;
}

const styles = StyleSheet.create({
  safe: { flex: 1, backgroundColor: colors.background },
  cameraBody: { flex: 1, minHeight: 0, width: '100%', maxWidth: 520, alignSelf: 'center' },
  viewfinderColumn: { flex: 1, minWidth: 0, minHeight: 0 },
  dock: { paddingTop: 10, paddingBottom: 12 },
  compactDock: { paddingTop: 3, paddingBottom: 5 },
  landscapeRail: { flexShrink: 0, minHeight: 0, justifyContent: 'space-between', paddingBottom: 8 },
  landscapeRailMiddle: { flex: 1, minHeight: 0, justifyContent: 'center' },
  lowerControls: { width: '100%', maxWidth: 420, alignSelf: 'center', overflow: 'hidden' },
  compactShutterRow: { height: 88, marginTop: 3 },
  shutterRow: { flexDirection: 'row', alignItems: 'center', paddingHorizontal: 12, height: 100, marginTop: 8 },
  shutterSlot: { flex: 1, minWidth: 0, alignItems: 'center', justifyContent: 'center' },
  landscapeShutterRow: { height: 78, marginTop: 0, paddingHorizontal: 4 },
  thumbnailButton: { width: 48, height: 48, borderRadius: 12, padding: 3, backgroundColor: '#282c27', overflow: 'hidden' },
  emptyThumb: { flex: 1, borderRadius: 9, backgroundColor: '#191c19', alignItems: 'center', justifyContent: 'center' },
  landscapeThumbnail: { width: 38, height: 38, borderRadius: 10 },
  countBadge: { position: 'absolute', bottom: 2, right: 2, borderRadius: 5, paddingVertical: 2, paddingHorizontal: 4, backgroundColor: '#191c19cc' },
  countText: { color: colors.cream, fontFamily: mono, fontSize: 8 },
  shutterOuter: { width: 80, height: 80, borderRadius: 40, borderWidth: 2, borderColor: '#c3c6b6', padding: 5, backgroundColor: '#171b15', boxShadow: '0px 4px 10px #00000040' },
  shutterDisabled: { opacity: 0.45 },
  landscapeShutterOuter: { width: 58, height: 58, borderRadius: 29, padding: 4 },
  shutterInner: { flex: 1, borderRadius: 35, alignItems: 'center', justifyContent: 'center', backgroundColor: colors.cream, borderWidth: 2, borderTopColor: '#fffbea', borderLeftColor: '#f6f3df', borderRightColor: '#c0beaa', borderBottomColor: '#a5a891' },
  cameraButton: { width: '100%', maxWidth: 94, height: 64, gap: 8, alignItems: 'center', justifyContent: 'center' },
  cameraCaption: { flexDirection: 'row', gap: 3, alignItems: 'center', maxWidth: '100%' },
  cameraButtonName: { flexShrink: 1, fontSize: 10, fontWeight: '500', color: colors.cream },
  toast: { position: 'absolute', top: 70, left: 28, right: 28, zIndex: 10, minHeight: 38, paddingHorizontal: 15, paddingVertical: 9, borderRadius: 14, alignItems: 'center', justifyContent: 'center', backgroundColor: '#30342eee', borderWidth: 1, borderColor: '#555849' },
  landscapeToast: { top: 8, left: 12, right: 12 },
  toastText: { color: colors.cream, fontSize: 11, textAlign: 'center' },
});
