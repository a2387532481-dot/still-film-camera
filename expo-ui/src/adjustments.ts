import { FilmPreset } from './presets';

// Shader units in state; Grain's 0–100% control maps to the core's 0–0.15 range.
export type FilmAdjustments = Pick<FilmPreset, 'exposureOffset' | 'lutIntensity' | 'grainIntensity' | 'vignetteStrength'>;

export const adjustmentControls = [
  { key: 'exposureOffset', label: 'Exposure', min: -1, max: 1, step: 0.01 },
  { key: 'lutIntensity', label: 'Intensity', min: 0, max: 1, step: 0.01 },
  { key: 'grainIntensity', label: 'Grain', min: 0, max: 0.15, step: 0.0015 },
  { key: 'vignetteStrength', label: 'Vignette', min: 0, max: 1, step: 0.01 },
] as const;

export function defaultAdjustments(preset: FilmPreset): FilmAdjustments {
  return {
    exposureOffset: preset.exposureOffset, lutIntensity: preset.lutIntensity,
    grainIntensity: preset.grainIntensity, vignetteStrength: preset.vignetteStrength,
  };
}

export function formatAdjustment(key: keyof FilmAdjustments, value: number) {
  if (key === 'exposureOffset') return `${value >= 0 ? '+' : ''}${value.toFixed(2)}`;
  return `${Math.round(value / (key === 'grainIntensity' ? 0.15 : 1) * 100)}%`;
}
