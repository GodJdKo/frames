import { useSettings } from './settings'

export const logoUrl = (name: string) => `frames-asset://logo/${encodeURIComponent(name)}`

/** Your own logo if you chose one in Settings, otherwise the Neptun mark in the accent colour (drawn from build/logo-mark.svg). */
export function LogoMark({ size = 26 }: { size?: number }) {
  const { logo } = useSettings()
  if (logo) return <img src={logoUrl(logo)} width={size} height={size} alt="" draggable={false} style={{ objectFit: 'contain', flex: 'none' }} />
  return (
    <svg width={size} height={size} viewBox="0 0 364.32 364.08" aria-label="Neptun" role="img" style={{ color: 'var(--accent)', flex: 'none' }}>
      <path fill="currentColor" fillRule="evenodd" d="M190.59,0c1.03.26,2.4.39,3.48.48,35.37,2.83,66.19,13.33,94.87,34.23,85.75,62.47,100.59,184.78,31.34,265.78-31.76,37.15-81.85,62.73-131.26,63.35-.41,0-1.07-.15-1.32.24h-11.52c-.25-.4-.91-.24-1.32-.24-13.57-.14-28.15-2.73-41.21-6.3C63.85,338.41,10.63,277.55,1.54,205.53l-1.47-15.69c.17-5.5-.22-11.06,0-16.56C3.76,81.74,80.71,3.95,172.36,0h18.24ZM177.83,49.99c-78.94,2.84-137.7,72.93-126.37,151.45,8.15,56.47,53.39,102.28,109.78,111,87.6,13.55,162.86-59.74,151.7-147.65-8.49-66.84-67.6-117.23-135.11-114.8Z" />
      <path fill="currentColor" d="M262.58,236.16h-53.51v-57.97c-.87-14.18-6.72-24.37-21.75-26-19.53-2.11-31.08,9.33-32.01,28.4v55.57s-53.26,0-53.26,0v-110.64h53.27v11.52c.4.08.49-.11.69-.39.77-1.12,1.6-3.64,2.39-5.05,11.21-19.95,35.62-26.72,57.24-24.04,32.99,4.08,45.88,28.67,46.95,59.6v69.01Z" />
    </svg>
  )
}
