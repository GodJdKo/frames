// Imported before anything else, so that text made while the app loads is already in the right language.
import { resolveLanguage, setLanguage } from '../shared/i18n'

const stored = JSON.parse(localStorage.getItem('frames.settings') ?? '{}').language ?? 'system'
export const language = resolveLanguage(stored, navigator.language)
setLanguage(language)
document.documentElement.lang = language
void window.studio.setLanguage(language)
