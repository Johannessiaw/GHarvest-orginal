/**
 * Collects a live structured DOM snapshot of the active GHarvest screen
 * for ai,asr,tts/src/ai/screenReader.ts so users who cannot read can hear
 * headings, prices, errors, empty required fields, and clickable actions.
 */

export interface CapturedScreenElement {
  label: string;
  type?: string;
  value?: string;
  required?: boolean;
  error?: string;
}

export interface CapturedScreenSnapshot {
  screenName: string;
  title: string;
  rawText: string;
  elements: CapturedScreenElement[];
  timestamp: string;
}

export function captureActiveScreenSnapshot(
  screenName: string,
  fallbackTitle: string
): CapturedScreenSnapshot {
  if (typeof document === 'undefined') {
    return {
      screenName,
      title: fallbackTitle,
      rawText: '',
      elements: [],
      timestamp: new Date().toISOString(),
    };
  }

  // Prefer the visible main content area or document body, excluding the voice dock/modal
  const headingEl = document.querySelector('main h1, h1, header h1, h2');
  const title = (headingEl?.textContent || fallbackTitle).replace(/\s+/g, ' ').trim().slice(0, 120);

  const root = document.querySelector('main') || document.body;
  const elements: CapturedScreenElement[] = [];
  const seenLabels = new Set<string>();

  const interactiveNodes = root.querySelectorAll('button, a, input, select, textarea');
  interactiveNodes.forEach((node) => {
    if (elements.length >= 45) return;
    const htmlEl = node as HTMLElement;
    // Skip hidden elements or Kofi voice assistant controls themselves
    if (
      htmlEl.closest('[aria-label="Kofi voice controls"]') ||
      htmlEl.closest('[data-kofi-modal="true"]') ||
      htmlEl.offsetParent === null
    ) {
      return;
    }

    const tag = htmlEl.tagName.toLowerCase();
    const ariaLabel = htmlEl.getAttribute('aria-label') || '';
    const textLabel = (htmlEl.textContent || '').replace(/\s+/g, ' ').trim();

    if (tag === 'input' || tag === 'textarea' || tag === 'select') {
      const inputEl = htmlEl as HTMLInputElement | HTMLTextAreaElement | HTMLSelectElement;
      const placeholder = 'placeholder' in inputEl ? inputEl.placeholder || '' : '';
      const label = (ariaLabel || placeholder || inputEl.name || tag).trim().slice(0, 80);
      if (!label) return;
      const val = inputEl.value ? (inputEl.type === 'password' ? 'entered' : inputEl.value.slice(0, 40)) : '';
      elements.push({
        label,
        type: 'input',
        value: val,
        required: inputEl.hasAttribute('required'),
      });
      return;
    }

    const label = (ariaLabel || textLabel).slice(0, 80);
    if (!label || label.length < 2) return;
    const key = label.toLowerCase();
    if (seenLabels.has(key)) return;
    seenLabels.add(key);

    elements.push({
      label,
      type: tag === 'a' ? 'link' : 'button',
    });
  });

  // Collect clean visible text lines from main content (excluding Kofi controls)
  const rawLines: string[] = [];
  const walker = document.createTreeWalker(root, NodeFilter.SHOW_TEXT);
  let node = walker.nextNode();
  while (node && rawLines.join(' ').length < 2400) {
    const parent = node.parentElement;
    if (
      parent &&
      !parent.closest('[aria-label="Kofi voice controls"]') &&
      !parent.closest('[data-kofi-modal="true"]') &&
      !['SCRIPT', 'STYLE', 'NOSCRIPT'].includes(parent.tagName)
    ) {
      const text = (node.nodeValue || '').replace(/\s+/g, ' ').trim();
      if (text.length >= 2) rawLines.push(text);
    }
    node = walker.nextNode();
  }

  return {
    screenName,
    title: title || fallbackTitle,
    rawText: Array.from(new Set(rawLines)).join('. ').slice(0, 2400),
    elements,
    timestamp: new Date().toISOString(),
  };
}
