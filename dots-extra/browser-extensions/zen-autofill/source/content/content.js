browser.runtime.onMessage.addListener((request, sender, sendResponse) => {
  if (request.action === 'extractFields') {
    const fields = extractFormFields();
    sendResponse({ fields: fields });
  } else if (request.action === 'fillFields') {
    fillFormFields(request.data);
    sendResponse({ success: true });
  }
  return true; // Indicates an async response
});

function queryAllInputs(root = document) {
  const selector = 'input:not([type="hidden"]):not([type="submit"]):not([type="button"]):not([type="reset"]):not([type="image"]), select, textarea, [contenteditable="true"]';
  let elements = Array.from(root.querySelectorAll(selector));

  // Traverse shadow DOMs if present (for Web Components, Lyte UI, Custom Elements)
  const allElements = Array.from(root.querySelectorAll('*'));
  allElements.forEach(el => {
    if (el.shadowRoot) {
      elements = elements.concat(queryAllInputs(el.shadowRoot));
    }
  });

  return elements;
}

function extractFormFields() {
  const inputs = queryAllInputs(document);
  const schema = [];

  inputs.forEach((input, index) => {
    // Generate a unique identifier for mapping if none exists
    const uid = input.id || input.name || `zen_autofill_${index}`;
    input.setAttribute('data-zen-autofill-id', uid);

    const labelText = getPreciseLabel(input);
    const tightContext = getTightContext(input, labelText);

    schema.push({
      uid: uid,
      tagName: input.tagName.toLowerCase(),
      type: input.type || 'text',
      name: input.name || '',
      id: input.id || '',
      placeholder: input.getAttribute('placeholder') || '',
      ariaLabel: input.getAttribute('aria-label') || '',
      extractedLabel: labelText,
      surroundingContext: tightContext
    });
  });

  return schema;
}

function getPreciseLabel(input) {
  // 1. Explicit label[for="id"] or label[for="name"]
  if (input.id) {
    try {
      const label = document.querySelector(`label[for="${CSS.escape(input.id)}"]`);
      if (label && label.innerText.trim()) return cleanText(label.innerText);
    } catch (e) {}
  }
  if (input.name) {
    try {
      const label = document.querySelector(`label[for="${CSS.escape(input.name)}"]`);
      if (label && label.innerText.trim()) return cleanText(label.innerText);
    } catch (e) {}
  }

  // 2. Enclosing <label>
  const enclosingLabel = input.closest('label');
  if (enclosingLabel) {
    const clone = enclosingLabel.cloneNode(true);
    clone.querySelectorAll('input, select, textarea').forEach(el => el.remove());
    if (clone.innerText.trim()) return cleanText(clone.innerText);
  }

  // 3. aria-labelledby
  const ariaLabelledBy = input.getAttribute('aria-labelledby');
  if (ariaLabelledBy) {
    const ids = ariaLabelledBy.split(' ');
    const texts = ids.map(id => document.getElementById(id)?.innerText || '').filter(t => t.trim());
    if (texts.length > 0) return cleanText(texts.join(' '));
  }

  // 4. Direct attributes (aria-label, placeholder, title)
  if (input.getAttribute('aria-label')) return cleanText(input.getAttribute('aria-label'));
  if (input.getAttribute('placeholder')) return cleanText(input.getAttribute('placeholder'));
  if (input.getAttribute('title')) return cleanText(input.getAttribute('title'));

  // 5. Custom framework label selectors (Zoho Recruit, Lyte UI, Workday, Lever, Greenhouse, Salesforce)
  const customLabelSelectors = [
    'lyte-input-label', 'cx-label', '.lyteFieldLabel', '.field-label',
    '.form-label', '.lbl', '[class*="label"]', '[class*="title"]', 'legend'
  ];
  const container = input.closest('.form-group, .field-wrapper, .field-container, lyte-field, cx-field, tr, td, [class*="field"], [class*="group"], [class*="row"]') || input.parentElement;
  if (container) {
    for (const sel of customLabelSelectors) {
      const lblEl = container.querySelector(sel);
      if (lblEl && lblEl !== input && !lblEl.contains(input) && lblEl.innerText.trim()) {
        return cleanText(lblEl.innerText);
      }
    }
  }

  // 6. Preceding sibling text nodes or elements (tight lookback)
  let prev = input.previousElementSibling;
  while (prev) {
    if (['LABEL', 'SPAN', 'P', 'DIV', 'H1', 'H2', 'H3', 'H4', 'H5', 'H6', 'LEGEND'].includes(prev.tagName)) {
      const txt = cleanText(prev.innerText);
      if (txt && txt.length > 0 && txt.length < 80) return txt;
    }
    prev = prev.previousElementSibling;
  }

  return '';
}

function getTightContext(input, labelText) {
  // Find tightest container wrapping only this field to prevent global form context bleed
  let container = input.parentElement;
  let attempts = 0;
  while (container && attempts < 3) {
    const inputsInside = container.querySelectorAll('input:not([type="hidden"]), select, textarea');
    if (inputsInside.length > 2 || container.tagName === 'FORM' || container.tagName === 'BODY') {
      break;
    }
    if (container.innerText.trim().length > 10) {
      break;
    }
    container = container.parentElement;
    attempts++;
  }

  if (!container) return labelText;

  let text = cleanText(container.innerText);
  if (labelText && text.startsWith(labelText)) {
    text = text.substring(labelText.length).trim();
  }

  return text.substring(0, 100);
}

function cleanText(str) {
  if (!str) return '';
  return str.replace(/\s+/g, ' ').replace(/[\*\:\#]/g, '').trim();
}

function formatFieldValue(input, rawValue) {
  if (rawValue === null || rawValue === undefined) return '';
  let val = String(rawValue).trim();

  // Strip Markdown link formats: [title](url) -> url
  val = val.replace(/\[([^\]]*)\]\((https?:\/\/[^\s)]+)\)/g, '$2').trim();

  // URL / Social Link field normalization
  if (/^https?:\/\//i.test(val) || /linkedin\.com|github\.com|twitter\.com/i.test(val)) {
    // Strip any accidental whitespace or newlines inside the URL
    val = val.replace(/\s+/g, '');

    const descriptorText = (
      (input.getAttribute('placeholder') || '') + ' ' +
      (input.getAttribute('aria-label') || '') + ' ' +
      (input.getAttribute('name') || '') + ' ' +
      (input.id || '')
    ).toLowerCase();

    // Check if the field expects ONLY the handle/slug/username
    const isHandleOnly = (
      descriptorText.includes('handle') ||
      descriptorText.includes('username') ||
      descriptorText.includes('id only') ||
      descriptorText.includes('slug')
    ) && !descriptorText.includes('url') && !descriptorText.includes('link') && input.type !== 'url';

    if (isHandleOnly) {
      const match = val.match(/(?:linkedin\.com\/in\/|github\.com\/|x\.com\/|twitter\.com\/)?([a-zA-Z0-9_\-\.]+)\/?$/i);
      if (match && match[1]) {
        return match[1];
      }
    }

    // Ensure valid protocol if needed
    if (input.type === 'url' && !/^https?:\/\//i.test(val)) {
      val = 'https://' + val;
    }
  } else if (input.type === 'email') {
    // Clean emails of any whitespace/newlines
    val = val.replace(/\s+/g, '');
  }

  return val;
}

function fillFormFields(mappingData) {
  for (const [uid, value] of Object.entries(mappingData)) {
    const input = document.querySelector(`[data-zen-autofill-id="${uid}"]`);
    if (!input) continue;

    const finalValue = formatFieldValue(input, value);

    if (input.type === 'checkbox' || input.type === 'radio') {
      const isChecked = ['true', 'yes', '1', 'on'].includes(String(finalValue).toLowerCase());
      if (input.checked !== isChecked) {
        input.click();
      }
    } else if (input.tagName.toLowerCase() === 'select') {
      setSelectValue(input, finalValue);
    } else {
      setNativeInputValue(input, finalValue);
    }

    highlightField(input);
  }
}

function setNativeInputValue(element, val) {
  element.focus();

  // Call native HTMLInputElement / HTMLTextAreaElement prototype setter to bypass framework wrappers (React, Vue, Angular, Lyte UI)
  const prototype = Object.getPrototypeOf(element);
  const descriptor = Object.getOwnPropertyDescriptor(prototype, 'value');

  if (descriptor && descriptor.set) {
    descriptor.set.call(element, val);
  } else {
    element.value = val;
  }

  // Dispatch full event pipeline so frameworks update internal component state
  element.dispatchEvent(new InputEvent('input', { bubbles: true, inputType: 'insertText', data: String(val) }));
  element.dispatchEvent(new Event('change', { bubbles: true }));
  element.dispatchEvent(new FocusEvent('blur', { bubbles: true }));
}

function setSelectValue(selectEl, targetValue) {
  const options = Array.from(selectEl.options);
  const targetLower = String(targetValue).toLowerCase().trim();

  let match = options.find(o => o.value.toLowerCase().trim() === targetLower);
  if (!match) match = options.find(o => o.innerText.toLowerCase().trim() === targetLower);
  if (!match) match = options.find(o => o.innerText.toLowerCase().includes(targetLower) || targetLower.includes(o.innerText.toLowerCase()));

  if (match) {
    selectEl.value = match.value;
    selectEl.dispatchEvent(new Event('change', { bubbles: true }));
  }
}

function highlightField(element) {
  const originalBg = element.style.backgroundColor;
  element.style.backgroundColor = '#e8f5e9';
  element.style.transition = 'background-color 0.3s ease';
  setTimeout(() => {
    element.style.backgroundColor = originalBg;
  }, 1500);
}
