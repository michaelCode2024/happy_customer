// Show language names in their own language on all public pages.
const names = {
  'zh-CN': '简体中文', en: 'English', es: 'Español', ja: '日本語', ko: '한국어', pt: 'Português',
}
export const siteLocales = (Object.keys(names) as Array<keyof typeof names>).map(code => ({
  code, nativeLabel: names[code], label: '', flag: code,
}))
