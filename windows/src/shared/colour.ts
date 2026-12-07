/** Hue in degrees, saturation and brightness from 0 to 1, as the colour wheel uses them. */
export interface HSB { h: number; s: number; b: number }

export function hexToHsb(hex: string): HSB {
  const [r, g, b] = hexToRgb(hex).map(v => v / 255)
  const max = Math.max(r, g, b), d = max - Math.min(r, g, b)
  const h = !d ? 0 : max === r ? ((g - b) / d + 6) % 6 : max === g ? (b - r) / d + 2 : (r - g) / d + 4
  return { h: h * 60, s: max ? d / max : 0, b: max }
}
export function hsbToHex({ h, s, b }: HSB): string {
  const f = (n: number) => { const k = (n + h / 60) % 6; return Math.round(255 * b * (1 - s * Math.max(0, Math.min(k, 4 - k, 1)))) }
  return rgbToHex([f(5), f(3), f(1)])
}
export const hexToRgb = (hex: string): number[] => [1, 3, 5].map(i => parseInt(hex.slice(i, i + 2), 16) || 0)
export const rgbToHex = (rgb: number[]): string => '#' + rgb.map(v => v.toString(16).padStart(2, '0')).join('').toUpperCase()
