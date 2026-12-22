import data from './data/presets.json';

export type AspectRatio = '16:9' | '4:3' | '1:1';
export type FrameOrientation = 'portrait' | 'landscape';
export type FramingState = { zoom: number; panX: number; panY: number };
export type FilmPreset = {
  id: string;
  name: string;
  subtitle: string;
  lutFileName: string;
  lutIntensity: number;
  grainIntensity: number;
  halationIntensity: number;
  lightLeakIntensity: number;
  chromaticAberration: number;
  vignetteStrength: number;
  exposureOffset: number;
  aspectRatio: AspectRatio | '3:2';
  supportsDateStamp: boolean;
  hasInstantFrame: boolean;
};

export const presets = data as FilmPreset[];
export const ratios: AspectRatio[] = ['4:3', '16:9', '1:1'];
export const effectiveRatioLabel = (ratio: AspectRatio, orientation: FrameOrientation) => {
  const parts = ratio.split(':');
  return orientation === 'portrait' ? parts.reverse().join(':') : ratio;
};
export const ratioValue = (ratio: AspectRatio, orientation: FrameOrientation) => {
  const [width, height] = ratio.split(':').map(Number);
  return orientation === 'portrait' ? height / width : width / height;
};

export const clampFraming = (framing: FramingState): FramingState => {
  const zoom = Number.isFinite(framing.zoom) ? Math.min(5, Math.max(1, framing.zoom)) : 1;
  const limit = (zoom - 1) / (2 * zoom);
  const clamp = (value: number) => Number.isFinite(value) ? Math.min(limit, Math.max(-limit, value)) : 0;
  return { zoom, panX: clamp(framing.panX), panY: clamp(framing.panY) };
};

export type CropRect = { originX: number; originY: number; width: number; height: number };

/** Integer crop preserving the selected aspect while matching the zoomed/panned window. */
export function framingCropRect(
  photoSize: { width: number; height: number },
  ratio: AspectRatio,
  orientation: FrameOrientation,
  framing: FramingState,
): CropRect {
  const safe = clampFraming(framing);
  const targetAspect = ratioValue(ratio, orientation);
  const unitLabel = effectiveRatioLabel(ratio, orientation).split(':').map(Number);
  const unitWidth = unitLabel[0];
  const unitHeight = unitLabel[1];
  const baseWidth = targetAspect <= photoSize.width / photoSize.height
    ? photoSize.height * targetAspect : photoSize.width;
  const baseHeight = baseWidth / targetAspect;
  const visibleWidth = baseWidth / safe.zoom;
  const visibleHeight = baseHeight / safe.zoom;
  const scale = Math.max(1, Math.floor(Math.min(visibleWidth / unitWidth, visibleHeight / unitHeight)));
  const width = Math.min(photoSize.width, unitWidth * scale);
  const height = Math.min(photoSize.height, unitHeight * scale);
  // Brightline drag and the saved source window move in the same direction.
  const centerX = photoSize.width / 2 + safe.panX * baseWidth;
  const centerY = photoSize.height / 2 + safe.panY * baseHeight;
  const originX = Math.max(0, Math.min(photoSize.width - width, centerX - width / 2));
  const originY = Math.max(0, Math.min(photoSize.height - height, centerY - height / 2));
  return { originX: Math.floor(originX), originY: Math.floor(originY), width, height };
}

export const filmStyles: Record<string, { tint: string; tintOpacity: number; shadow: string; shadowOpacity: number; highlight: string; highlightOpacity: number; accent: string; cardColor: string; leak?: string }> = {
  cpm35: { tint: '#e8a035', tintOpacity: 0.24, shadow: '#6b351c', shadowOpacity: 0.14, highlight: '#fff0c8', highlightOpacity: 0.10, accent: '#cdbb8b', cardColor: '#35362c' },
  'fuji-nc': { tint: '#3c5a63', tintOpacity: 0.11, shadow: '#1b2022', shadowOpacity: 0.13, highlight: '#f7efe3', highlightOpacity: 0.07, accent: '#b5bdc6', cardColor: '#2c3239' },
  'd-classic': { tint: '#d8c2b8', tintOpacity: 0.22, shadow: '#c98c84', shadowOpacity: 0.22, highlight: '#f3d8c8', highlightOpacity: 0.10, accent: '#c3b5a1', cardColor: '#39312f' },
  'ccd-r': { tint: '#4aa8e0', tintOpacity: 0.22, shadow: '#2d668c', shadowOpacity: 0.10, highlight: '#dceeff', highlightOpacity: 0.12, accent: '#a9b3b8', cardColor: '#2a353b' },
  '135-half': { tint: '#d45a1c', tintOpacity: 0.28, shadow: '#4a1b12', shadowOpacity: 0.24, highlight: '#edb06a', highlightOpacity: 0.08, accent: '#b4b998', cardColor: '#38372b', leak: '#ff4a18' },
  'gr3-neg': { tint: '#5d7484', tintOpacity: 0.16, shadow: '#111d2a', shadowOpacity: 0.20, highlight: '#e7f1f4', highlightOpacity: 0.09, accent: '#4d8ef7', cardColor: '#1f252d' },
  'lumix-l': { tint: '#4a7f86', tintOpacity: 0.14, shadow: '#142426', shadowOpacity: 0.14, highlight: '#f2f5f3', highlightOpacity: 0.08, accent: '#c9d4d2', cardColor: '#232c2d' },
  'inst-p': { tint: '#d9d3a8', tintOpacity: 0.24, shadow: '#263a35', shadowOpacity: 0.20, highlight: '#f7efd9', highlightOpacity: 0.14, accent: '#f5f4ef', cardColor: '#33322c' },
};

export function formatDateStamp(date: Date) {
  const pad = (value: number) => String(value).padStart(2, '0');
  return `'${pad(date.getFullYear() % 100)} ${pad(date.getMonth() + 1)} ${pad(date.getDate())}`;
}

export type CapturedFrame = {
  adjustments: import('./adjustments').FilmAdjustments;
  uri: string;
  preset: FilmPreset;
  ratio: AspectRatio;
  frameOrientation: FrameOrientation;
  framing: FramingState;
  photoSize?: { width: number; height: number };
  dateStamp: boolean;
  capturedAt: Date;
  number: number;
};
