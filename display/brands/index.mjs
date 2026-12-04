// Canlı Ayna markaları: Koton (kadın) ve Kiğılı (erkek).
import { kigili } from './kigili.mjs';
import { koton } from './koton.mjs';

export const BRANDS = [koton, kigili];
export const brand = (id) => BRANDS.find((b) => b.id === id) ?? null;
export const defaultBrand = () => BRANDS.find((b) => b.firstCombo()) ?? BRANDS[0];
export const startAll = (log) => BRANDS.forEach((b) => b.start(log));
