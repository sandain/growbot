// The requests of GrowBot's pages, such as the calibration page.
'use strict';

// Post fields to a page's request, with the page's form token, and return its
// answer. An error carries the HTTP status, and the answer. A refusal of the
// role check is text, not JSON.
async function sendRequest (url, token, fields) {
  const response = await fetch (url, {
    method: 'POST',
    headers: { 'X-CSRF-Token': token },
    body: new URLSearchParams (fields || {}),
    credentials: 'same-origin'
  });
  const text = await response.text ();
  let answer;
  try {
    answer = JSON.parse (text);
  }
  catch (e) {
    answer = { error: text.trim () || response.statusText };
  }
  if (!response.ok) {
    const error = new Error (answer.error || response.statusText);
    error.status = response.status;
    error.answer = answer;
    throw error;
  }
  return answer;
}
