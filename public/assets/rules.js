// The rules page: turns the automatic responses off, or on once the operator
// confirms it.
'use strict';

(function () {
  const button = document.getElementById ('rules-switch');
  if (!button) {
    return;
  }
  const errorLine = document.getElementById ('rules-error');

  button.addEventListener ('click', async function () {
    // What the button turns them to: 1 is on, 0 is off.
    const on = button.dataset.on;
    if (on === '1' && !confirm (
      'Turn the automatic responses on? Rules may then dose and email.'
    )) {
      return;
    }
    errorLine.textContent = '';
    try {
      await sendRequest ('/rules/automatic', button.dataset.token, { on: on });
      // Show the page as it is now, with the rules' latest state.
      location.reload ();
    }
    catch (error) {
      errorLine.textContent = error.message;
    }
  });
}) ();
