browser.runtime.onMessage.addListener((request, sender, sendResponse) => {
  if (request.action === "startAutoFill") {
    handleAutoFill(request.tabId).then(sendResponse).catch(err => sendResponse({ success: false, error: err.message }));
    return true; // Keep the message channel open for async response
  }
});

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

    // Check for email split across lines
    if (/[a-zA-Z0-9._%+-]+$/.test(trimmed) && i + 1 < lines.length) {
      const nextLine = lines[i + 1].trim();
      if (/^@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}/.test(nextLine)) {
        line = line.replace(/[\r\n]+$/, '').trimEnd() + nextLine;
        i++;
      }
    }

    cleanedLines.push(line);
    i++;
  }

  return cleanedLines.join('\n');
}

async function sendMessageToTabWithAutoInject(tabId, message) {
  try {
    return await browser.tabs.sendMessage(tabId, message);
  } catch (err) {
    const isConnErr = !err || err.message?.includes("Receiving end does not exist") || err.message?.includes("Could not establish connection");
    if (isConnErr && browser.scripting && browser.scripting.executeScript) {
      try {
        await browser.scripting.executeScript({
          target: { tabId: tabId },
          files: ["content/content.js"]
        });
        await new Promise(resolve => setTimeout(resolve, 150));
        return await browser.tabs.sendMessage(tabId, message);
      } catch (injectErr) {
        throw new Error("Unable to connect to this tab. AutoFill cannot run on restricted or internal browser pages.");
      }
    }
    throw err;
  }
}

async function handleAutoFill(tabId) {
  try {
    // 1. Get Settings from Storage
    const settings = await browser.storage.local.get(['apiEndpoint', 'resumeText']);
    const endpoint = settings.apiEndpoint || 'http://127.0.0.1:8765/chat';
    let resume = settings.resumeText;

    if (!resume || resume.trim() === '') {
      throw new Error("Resume text is empty. Please configure it in settings.");
    }

    resume = sanitizeResumeText(resume);

    // 2. Request extracted fields from Content Script (auto-injects if missing)
    const extractionResponse = await sendMessageToTabWithAutoInject(tabId, { action: "extractFields" });
    const fields = extractionResponse ? extractionResponse.fields : null;

    if (!fields || fields.length === 0) {
      throw new Error("No fillable fields found on this page.");
    }

    // 3. Call Gemini Web-To-API
    const mappingData = await fetchMappingFromGemini(endpoint, resume, fields);

    // 4. Send Mapping back to Content Script to fill fields
    const fillResponse = await sendMessageToTabWithAutoInject(tabId, { action: "fillFields", data: mappingData });

    return { success: true };
  } catch (error) {
    console.error("AutoFill Error:", error);
    return { success: false, error: error.message };
  }
}

async function fetchMappingFromGemini(endpoint, resume, fields) {
  const systemPrompt = `You are an expert, highly accurate automated form-filling assistant specialized in job applications.
Your task is to analyze a candidate's resume and map the information accurately to a provided set of form fields.

Follow these rules STRICTLY:
1. FIELD IDENTIFICATION & DISAMBIGUATION:
   - Carefully inspect each field's 'extractedLabel', 'name', 'id', 'placeholder', 'ariaLabel', and 'surroundingContext'.
   - Distinguish 'First Name' vs 'Last Name' vs 'Full Name':
     * For 'First Name': provide ONLY the candidate's first name.
     * For 'Last Name' / 'Surname': provide ONLY the candidate's last name.
     * For 'Full Name' / 'Name': provide full name.
   - Distinguish contact details:
     * 'Email': raw clean email address only.
     * 'Phone' / 'Mobile': raw phone number with country code if available.
     * 'LinkedIn': MUST include the complete candidate username/path (e.g. www.linkedin.com/in/pankajbhandari2004/). To prevent web link formatting loss, output without the 'https://' prefix (e.g. 'www.linkedin.com/in/pankajbhandari2004/'). NEVER truncate to just domain roots.
     * 'GitHub': MUST include the full candidate username/path without https:// (e.g. 'github.com/auysh8').
     * 'Portfolio' / 'Website': Complete path without https:// (e.g. 'portfolio.example.com').
     * 'Username / Handle only fields': If the field explicitly asks ONLY for handle/username (e.g. 'LinkedIn username' or has a static domain prefix in UI), provide just the slug (e.g. 'pankajbhandari2004').
   - Distinguish compensation & notice:
     * 'Current CTC / Salary' vs 'Expected CTC / Salary' vs 'Notice Period' vs 'Total Experience'.

2. OPEN-ENDED & COVER LETTER FIELDS:
   - For open-ended questions, essay prompts, or cover letter fields (e.g., "Cover Letter", "Why should we hire you?", "Summary of experience", "Tell us about yourself"):
     Draft a concise, compelling, professional response using the candidate's skills, experience, and background from the resume. Do NOT skip cover letter or open-ended essay fields.

3. STRICT SKIP RULE FOR MISSING SPECIFIC METRICS:
   - For specific numerical fields (e.g. "Expected Stipend", "Reference phone number") where the exact number is NOT in the resume, SKIP IT. Do not guess unstated numbers or URLs.

4. MULTIPLE CHOICE / SELECT FIELDS:
   - For select dropdowns or option fields, match the option value or text closest to the candidate's background.

5. OUTPUT FORMAT:
   - Output the final mapping as a valid JSON object wrapped EXACTLY inside <json> and </json> tags.
   - Format: { "<field_uid>": "<value_to_fill>" }
   - Do not include skipped fields in the JSON.`;

  const userPrompt = `
Candidate Resume / Profile:
"""
${resume}
"""

Web Form Fields Schema:
"""
${JSON.stringify(fields, null, 2)}
"""
`;

  const fullPrompt = systemPrompt + "\n\n" + userPrompt;

  let response;
  try {
    response = await fetch(endpoint, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json'
      },
      body: JSON.stringify({
        prompt: fullPrompt
      })
    });
  } catch (fetchErr) {
    throw new Error(`Cannot connect to AI server at ${endpoint}. Please ensure the gemini-server service is running.`);
  }

  if (!response.ok) {
    const errorText = await response.text();
    throw new Error(`API Error (${response.status}): ${errorText}`);
  }

  const reader = response.body.getReader();
  const decoder = new TextDecoder("utf-8");
  let rawContent = "";
  let buffer = "";

  while (true) {
    const { done, value } = await reader.read();

    if (value) {
      buffer += decoder.decode(value, { stream: true });
      const lines = buffer.split('\n');
      buffer = lines.pop();

      for (const line of lines) {
        if (line.trim() === '') continue;
        if (line.startsWith('data: ')) {
          let data;
          try {
            data = JSON.parse(line.substring(6));
          } catch (e) {
            console.error("Failed to parse SSE line:", line);
            continue;
          }
          if (data.error) {
            throw new Error(`Gemini Server Error: ${data.error}`);
          }
          if (data.text) {
            rawContent += data.text;
          }
        }
      }
    }

    if (done) {
      if (buffer.trim() !== '' && buffer.startsWith('data: ')) {
        try {
          const data = JSON.parse(buffer.substring(6));
          if (data.error) throw new Error(`Gemini Server Error: ${data.error}`);
          if (data.text) rawContent += data.text;
        } catch (e) {
          if (e.message && e.message.startsWith('Gemini Server Error:')) throw e;
        }
      }
      break;
    }
  }

  let cleanedContent = rawContent.trim();

  let jsonStr = cleanedContent;
  const jsonTagMatch = cleanedContent.match(/<json>([\s\S]*?)<\/json>/i);
  const mdMatch = cleanedContent.match(/```json\n?([\s\S]*?)\n?```/i);
  const braceMatch = cleanedContent.match(/\{[\s\S]*\}/);
  const arrayMatch = cleanedContent.match(/\[[\s\S]*\]/);

  if (jsonTagMatch) {
    jsonStr = jsonTagMatch[1].trim();
  } else if (mdMatch) {
    jsonStr = mdMatch[1].trim();
  } else if (braceMatch) {
    jsonStr = braceMatch[0];
  } else if (arrayMatch) {
    jsonStr = arrayMatch[0];
  }

  try {
    const parsed = JSON.parse(jsonStr);
    const mapping = {};
    if (Array.isArray(parsed)) {
      parsed.forEach(item => {
        if (item && item.uid) {
          mapping[item.uid] = item.value ?? item.text ?? '';
        }
      });
      return mapping;
    }
    return parsed;
  } catch (e) {
    console.error("Failed to parse Gemini response:", rawContent);
    throw new Error(`Parse Failed. raw: ${rawContent.substring(0, 100)}...`);
  }
}
