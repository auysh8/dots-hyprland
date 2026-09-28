function sanitizeResumeText(text) {
  if (!text) return "";
  const lines = text.split(/\r?\n/);
  const cleanedLines = [];
  let i = 0;

  while (i < lines.length) {
    let line = lines[i];
    const trimmed = line.trim();

    // Check if line ends with a URL prefix or trailing slash of a domain
    const isPartialUrl = (
      /https?:\/\/[^\s]+[\/:=]$/i.test(trimmed) ||
      /https?:\/\/(?:www\.)?linkedin\.com\/in\/?$/i.test(trimmed) ||
      /https?:\/\/(?:www\.)?github\.com\/?$/i.test(trimmed)
    );

    if (isPartialUrl && i + 1 < lines.length) {
      const nextLine = lines[i + 1].trim();
      // If the next line is a slug/identifier and not a new section header
      if (nextLine && !/^(?:[A-Z][a-zA-Z\s]{1,25}:|[A-Z\s]{3,})/i.test(nextLine) && /^[a-zA-Z0-9_\-\.\/\?=&%#]+$/.test(nextLine)) {
        line = line.replace(/[\r\n]+$/, '').trimEnd() + (line.endsWith('/') ? '' : '') + nextLine;
        i++;
      }
    }

    // Also check for email split across lines (e.g. username \n @domain.com)
    if (/[a-zA-Z0-9._%+-]+$/.test(trimmed) && i + 1 < lines.length) {
      const nextLine = lines[i + 1].trim();
      if (/^@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}/.test(nextLine)) {
        line = line.replace(/[\r\n]+$/, '').trimEnd() + nextLine;
        i++;
      }
    }

    cleanedLines.append ? cleanedLines.append(line) : cleanedLines.push(line);
    i++;
  }

  return cleanedLines.join('\n');
}

document.addEventListener('DOMContentLoaded', () => {
  // Tab Navigation
  const tabBtns = document.querySelectorAll('.tab-btn');
  const tabContents = document.querySelectorAll('.tab-content');

  tabBtns.forEach(btn => {
    btn.addEventListener('click', () => {
      // Remove active classes
      tabBtns.forEach(b => b.classList.remove('active'));
      tabContents.forEach(c => c.classList.remove('active'));
      
      // Add active class to clicked
      btn.classList.add('active');
      const targetId = btn.getAttribute('data-target');
      document.getElementById(targetId).classList.add('active');
    });
  });

  // Load Settings
  const apiEndpointInput = document.getElementById('api-endpoint');
  const resumeTextInput = document.getElementById('resume-text');
  
  if (typeof browser !== 'undefined' && browser.storage) {
    browser.storage.local.get(['apiEndpoint', 'resumeText']).then(result => {
      if (result.apiEndpoint) apiEndpointInput.value = result.apiEndpoint;
      if (result.resumeText) {
        const sanitized = sanitizeResumeText(result.resumeText);
        resumeTextInput.value = sanitized;
        if (sanitized !== result.resumeText) {
          browser.storage.local.set({ resumeText: sanitized });
        }
      }
    });
  }

  // Auto-clean resume when pasted
  resumeTextInput.addEventListener('paste', () => {
    setTimeout(() => {
      resumeTextInput.value = sanitizeResumeText(resumeTextInput.value);
    }, 10);
  });

  // Save Settings
  const btnSave = document.getElementById('btn-save-settings');
  const settingsStatus = document.getElementById('settings-status');

  btnSave.addEventListener('click', () => {
    const apiEndpoint = apiEndpointInput.value;
    const cleanResume = sanitizeResumeText(resumeTextInput.value);
    resumeTextInput.value = cleanResume;

    if (typeof browser !== 'undefined' && browser.storage) {
      browser.storage.local.set({ apiEndpoint, resumeText: cleanResume }).then(() => {
        settingsStatus.textContent = 'Settings saved successfully!';
        settingsStatus.style.color = '#4CAF50';
        setTimeout(() => { settingsStatus.textContent = ''; }, 3000);
      });
    }
  });

  // Auto-Fill Trigger
  const btnAutofill = document.getElementById('btn-autofill');
  const statusMsg = document.getElementById('status-message');

  btnAutofill.addEventListener('click', () => {
    statusMsg.textContent = 'Analyzing page and generating mapping...';
    statusMsg.style.color = 'var(--text-color)';
    btnAutofill.disabled = true;

    if (typeof browser !== 'undefined') {
      browser.tabs.query({ active: true, currentWindow: true }).then(tabs => {
        const activeTab = tabs[0];
        // Send message to background script to initiate the process
        browser.runtime.sendMessage({
          action: "startAutoFill",
          tabId: activeTab.id
        }).then(response => {
          btnAutofill.disabled = false;
          if (response && response.success) {
            statusMsg.textContent = 'Auto-fill completed!';
            statusMsg.style.color = '#4CAF50';
          } else {
            statusMsg.textContent = 'Error: ' + (response ? response.error : 'Unknown error');
            statusMsg.style.color = '#F44336';
          }
        }).catch(err => {
          btnAutofill.disabled = false;
          statusMsg.textContent = 'Error: ' + err.message;
          statusMsg.style.color = '#F44336';
        });
      });
    } else {
      statusMsg.textContent = 'Browser API not available.';
    }
  });
});
