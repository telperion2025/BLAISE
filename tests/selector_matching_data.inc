{ Made by tools/selector_matching.py; do not edit. Pages, and for each selector the numbers of the elements that
  match in Chromium 150, or a - if the selector is wrong. }
  kPages: array[0..2] of AnsiString = (
    { forms }
    '<!DOCTYPE html>'#10'<html><body>'#10'<form id="f"><input name="a" required><input name="b" value="x"' +
      ' required><input type="email" value="a@b.c"><input type="email" value="a@"><input'#10'type="email" m' +
      'ultiple value="a@b.c, d@e.f"><input type="url" value="http://a/"><input type="url" value="a b"><inpu' +
      't type="number" min="1" max="5"'#10'value="3"><input type="number" min="1" max="5" value="7"><input ' +
      'type="number" min="1" step="2" value="4"><input type="number" value="x"'#10'required><input type="ra' +
      'nge" min="1" max="5" value="9"><input type="date" min="2020-01-01" value="2019-12-31"><input type="d' +
      'ate"'#10'min="2020-01-01" value="2020-02-30"><input type="time" min="09:00" max="10:00" value="09:30' +
      '"><input type="week" max="2020-W10"'#10'value="2020-W53"><input type="checkbox" checked><input type=' +
      '"checkbox" required><input type="radio" name="r" checked><input type="radio"'#10'name="r" checked><i' +
      'nput type="radio" name="s"><input type="radio" name="s" required><input type="TEXT" placeholder="p">' +
      '<input'#10'placeholder="p" value="v"><input type="hidden" required><input readonly required><button>' +
      'a</button><button type="button">b</button><input'#10'type="submit"><textarea required></textarea><te' +
      'xtarea readonly></textarea><textarea placeholder="p">'#10'</textarea></form>'#10'<input type="radio"' +
      ' name="s" checked form="f"><input type="submit" form="f"><input type="checkbox" list="l"><datalist i' +
      'd="l"><option'#10'selected>o</option></datalist><input list="l">'#10'<fieldset disabled><legend><inp' +
      'ut></legend><legend><input></legend><input><select><option></option></select><fieldset><button>c</bu' +
      'tton></fieldset></fieldset>'#10'<fieldset><input required></fieldset><fieldset><input></fieldset>'#10 +
      '<select><option disabled>1</option><option>2</option><optgroup disabled><option>3</option></optgroup' +
      '></select>'#10'<select><option selected>1</option><option selected>2</option></select><select multip' +
      'le><option selected>1</option><option selected>2</option></select>'#10'<select size="3"><option>1</o' +
      'ption></select><select required><option value="">choose</option><option>1</option></select><select d' +
      'isabled'#10'required><option>1</option></select>'#10'<progress></progress><progress value="1"></prog' +
      'ress><output></output><meter></meter>'#10'<div contenteditable><p>x</p><div contenteditable="false">' +
      '<p>y</p></div></div>'#10'</body></html>'#10,
    { quirks }
    '<html><body class="Abc DEF"><p id="Test" class="abc">p</p><P ID="test">q</P><div CLASS="def">d<form ' +
      'id="outer"><form id="inner"><input required></form></div>'#10'<table><form id="t"><tr><td><input typ' +
      'e="submit"></td></tr></form></table></body></html>'#10,
    { tree }
    '<!DOCTYPE html>'#10'<html lang="en-GB"><head><meta charset="utf-8"><meta http-equiv="content-languag' +
      'e" content="nl"><title>A tree</title></head>'#10'<body class="a b">'#10'<div id="top" class="a  c'#10 +
      'd"><p id="Test">one <a href="x">link</a> <a>none</a></p><p lang="de-AT">zwei <b>x</b><i></i></p><!--' +
      ' c --></div>'#10'<div dir="rtl"><span> </span><span><!-- c --></span><bdi>abc</bdi><bdi>'#215#169#215 +
      #156#215#149#215#157'</bdi><p dir="auto">'#215#169#215#156#215#149#215#157' a</p><p dir="auto">a '#215 +
      #169#215#156#215#149#215#157'</p></div>'#10'<ul><li>1<li class="x">2<li>3<li class="x">4<li>5<li clas' +
      's="x">6</ul>'#10'<table><tbody><tr><td>a<td>b<td>c<tr><td>d<td>e<td>f</table>'#10'<div lang=""><p xm' +
      'l:lang="fr">p</p><p lang="FR-ca">p</p></div>'#10'<svg viewBox="0 0 1 1" class="a"><linearGradient id' +
      '="g"/><a href="y"/><foreignObject><p>in</p></foreignObject></svg>'#10'<math><mi>x</mi></math>'#10'<x' +
      '-thing></x-thing><annotation-xml></annotation-xml><button is="x-b"></button><details open><summary>s' +
      '</summary><p>t</p></details>'#10'<div data-a="one two" data-b="" title="Test-x"><section><section><p' +
      ' class="deep">p</p><h2>h</h2></section></section></div>'#10'<video muted></video><audio></audio>'#10 +
      '</body></html>'#10);
  kSelectorTests: array[0..167] of TSelectorTest = (
    (Selector: ':root'; Answers: (
      '0',
      '0',
      '0')),
    (Selector: ':empty'; Answers: (
      '1 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 32 33 34 35 36 37 38 41 44' +
      ' 46 47 49 53 55 74 75 76 77',
      '1 7 9 13',
      '2 3 12 15 41 42 47 48 49 58 59')),
    (Selector: ':first-child'; Answers: (
      '0 1 3 4 40 43 44 46 49 51 53 55 57 60 62 65 68 70 73 79 81',
      '0 1 3 6 7 9 11 12 13',
      '0 1 2 6 7 8 11 14 21 28 29 30 34 38 41 44 46 51 54 55 56')),
    (Selector: ':last-child'; Answers: (
      '0 2 35 40 44 46 49 50 51 53 55 59 60 63 66 68 71 73 78 80 81',
      '0 2 6 7 8 10 11 12 13',
      '0 4 5 9 10 12 19 26 28 32 33 36 39 43 44 46 52 54 55 57 59')),
    (Selector: ':only-child'; Answers: (
      '0 40 44 46 49 51 53 55 60 68 73 81',
      '0 6 7 11 12 13',
      '0 28 44 46 54 55')),
    (Selector: ':first-of-type'; Answers: (
      '0 1 2 3 4 30 33 36 39 40 42 43 44 46 47 48 49 50 51 53 55 56 57 59 60 62 65 68 70 73 74 76 77 78 79 ' +
      '80 81',
      '0 1 2 3 5 6 7 8 9 10 11 12 13',
      '0 1 2 4 5 6 7 8 11 12 14 16 18 20 21 27 28 29 30 34 38 40 41 42 43 44 45 46 47 48 49 50 51 52 54 55 ' +
      '56 57 58 59')),
    (Selector: ':last-of-type'; Answers: (
      '0 1 2 3 31 32 35 39 40 41 44 45 46 47 48 49 50 51 53 54 55 58 59 60 63 66 68 71 72 73 75 76 77 78 79' +
      ' 80 81',
      '0 1 2 4 5 6 7 8 9 10 11 12 13',
      '0 1 3 4 5 9 10 11 12 15 17 19 20 26 27 28 32 33 36 39 40 41 42 43 44 45 46 47 48 49 50 51 52 53 54 5' +
      '5 56 57 58 59')),
    (Selector: ':only-of-type'; Answers: (
      '0 1 2 3 39 40 44 46 47 48 49 50 51 53 55 59 60 68 73 76 77 78 79 80 81',
      '0 1 2 5 6 7 8 9 10 11 12 13',
      '0 1 4 5 11 12 20 27 28 40 41 42 43 44 45 46 47 48 49 50 51 52 54 55 56 57 58 59')),
    (Selector: ':nth-child(2n+1)'; Answers: (
      '0 1 3 4 6 8 10 12 14 16 18 20 22 24 26 28 30 32 34 37 39 40 42 43 44 46 47 49 50 51 53 54 55 57 59 6' +
      '0 61 62 65 67 68 70 72 73 75 77 79 81',
      '0 1 3 5 6 7 9 11 12 13',
      '0 1 2 4 6 7 8 11 14 16 18 20 21 23 25 28 29 30 32 34 36 37 38 41 43 44 45 46 48 50 51 54 55 56 58')),
    (Selector: ':nth-child(3)'; Answers: (
      '6 37 47 59',
      '5',
      '4 16 20 23 32 36 43')),
    (Selector: ':nth-child(-n+2)'; Answers: (
      '0 1 2 3 4 5 36 40 43 44 45 46 49 51 53 55 57 58 60 62 63 65 66 68 70 71 73 79 80 81',
      '0 1 2 3 4 6 7 9 10 11 12 13',
      '0 1 2 3 5 6 7 8 9 10 11 12 13 14 15 21 22 28 29 30 31 33 34 35 38 39 41 42 44 46 51 52 54 55 56 57')),
    (Selector: ':nth-last-child(2n)'; Answers: (
      '1 3 4 6 8 10 12 14 16 18 20 22 24 26 28 30 32 34 37 39 42 45 48 54 58 61 62 65 67 70 72 75 77 79',
      '1 3 5 9',
      '1 3 6 7 8 11 14 16 18 20 21 23 25 29 31 35 37 38 42 45 48 50 51 56 58')),
    (Selector: ':nth-last-child(1)'; Answers: (
      '0 2 35 40 44 46 49 50 51 53 55 59 60 63 66 68 71 73 78 80 81',
      '0 2 6 7 8 10 11 12 13',
      '0 4 5 9 10 12 19 26 28 32 33 36 39 43 44 46 52 54 55 57 59')),
    (Selector: ':nth-of-type(2)'; Answers: (
      '5 31 34 37 45 52 58 61 63 66 71 75',
      '4',
      '3 9 10 13 15 17 19 22 31 33 35 39')),
    (Selector: ':nth-of-type(2n)'; Answers: (
      '5 7 9 11 13 15 17 19 21 23 25 27 29 31 34 37 41 45 52 58 61 63 66 67 71 72 75',
      '4',
      '3 9 10 13 15 17 19 22 24 26 31 33 35 39 53')),
    (Selector: ':nth-last-of-type(2)'; Answers: (
      '29 30 34 38 43 52 57 62 65 69 70 74',
      '3',
      '2 7 8 14 16 18 25 29 31 35 37 38')),
    (Selector: ':nth-child(2 of div, span)'; Answers: (
      '',
      '',
      '13 15')),
    (Selector: ':nth-last-child(odd of [id])'; Answers: (
      '39',
      '4 6 9',
      '6 7 41')),
    (Selector: ':any-link'; Answers: (
      '',
      '',
      '8 42')),
    (Selector: ':link'; Answers: (
      '',
      '',
      '8 42')),
    (Selector: ':visited'; Answers: (
      '',
      '',
      '')),
    (Selector: ':enabled'; Answers: (
      '4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 4' +
      '0 41 44 52 53 54 55 56 58 61 62 63 64 65 66 67 68 69 70 71',
      '7 13',
      '49')),
    (Selector: ':disabled'; Answers: (
      '42 46 47 48 49 50 51 57 59 60 72 73',
      '',
      '')),
    (Selector: ':checked'; Answers: (
      '20 23 36 40 49 58 63 65 66 70 73',
      '',
      '')),
    (Selector: ':indeterminate'; Answers: (
      '74',
      '',
      '')),
    (Selector: ':default'; Answers: (
      '20 22 23 30 36 40 62 63 65 66',
      '13',
      '')),
    (Selector: ':required'; Answers: (
      '4 5 14 21 25 29 33 53 69 72',
      '7',
      '')),
    (Selector: ':optional'; Answers: (
      '6 7 8 9 10 11 12 13 15 16 17 18 19 20 22 23 24 26 27 28 30 31 32 34 35 36 37 38 41 44 46 47 48 51 55' +
      ' 56 61 64 67',
      '13',
      '49')),
    (Selector: ':read-only'; Answers: (
      '0 1 2 3 15 20 21 22 23 24 25 28 29 30 31 32 34 36 37 38 39 40 42 43 45 46 47 48 49 50 51 52 54 56 57' +
      ' 58 59 60 61 62 63 64 65 66 67 68 69 70 71 72 73 74 75 76 77 80 81',
      '0 1 2 3 4 5 6 8 9 10 11 12 13',
      '0 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36' +
      ' 37 38 39 44 47 48 49 50 51 52 53 54 55 56 57 58 59')),
    (Selector: ':read-write'; Answers: (
      '4 5 6 7 8 9 10 11 12 13 14 16 17 18 19 26 27 33 35 41 44 53 55 78 79',
      '7',
      '')),
    (Selector: ':placeholder-shown'; Answers: (
      '26 35',
      '',
      '')),
    (Selector: ':valid'; Answers: (
      '5 6 8 9 11 15 17 18 20 22 23 24 25 26 27 30 32 35 36 37 38 41 42 44 50 54 55 56 61 64 67',
      '9 13',
      '49')),
    (Selector: ':invalid'; Answers: (
      '3 4 7 10 12 13 14 16 19 21 33 52 53 69',
      '6 7',
      '')),
    (Selector: ':in-range'; Answers: (
      '11 13 14 15 17 18',
      '',
      '')),
    (Selector: ':out-of-range'; Answers: (
      '12 16 19',
      '',
      '')),
    (Selector: ':user-valid'; Answers: (
      '',
      '',
      '')),
    (Selector: ':user-invalid'; Answers: (
      '',
      '',
      '')),
    (Selector: ':open'; Answers: (
      '',
      '',
      '50')),
    (Selector: ':defined'; Answers: (
      '0 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36' +
      ' 37 38 39 40 41 42 43 44 45 46 47 48 49 50 51 52 53 54 55 56 57 58 59 60 61 62 63 64 65 66 67 68 69 ' +
      '70 71 72 73 74 75 76 77 78 79 80 81',
      '0 1 2 3 4 5 6 7 8 9 10 11 12 13',
      '0 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36' +
      ' 37 38 39 40 41 42 43 44 45 46 48 50 51 52 53 54 55 56 57 58 59')),
    (Selector: ':focus'; Answers: (
      '',
      '',
      '')),
    (Selector: ':active'; Answers: (
      '',
      '',
      '')),
    (Selector: ':target'; Answers: (
      '',
      '',
      '')),
    (Selector: ':lang(en)'; Answers: (
      '',
      '',
      '0 1 2 3 4 5 6 7 8 9 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 40 41 42' +
      ' 43 44 45 46 47 48 49 50 51 52 53 54 55 56 57 58 59')),
    (Selector: ':lang(de)'; Answers: (
      '',
      '',
      '10 11 12')),
    (Selector: ':lang(fr)'; Answers: (
      '',
      '',
      '39')),
    (Selector: ':lang(zh)'; Answers: (
      '',
      '',
      '')),
    (Selector: ':lang("")'; Answers: (
      '-',
      '-',
      '-')),
    (Selector: ':dir(ltr)'; Answers: (
      '0 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36' +
      ' 37 38 39 40 41 42 43 44 45 46 47 48 49 50 51 52 53 54 55 56 57 58 59 60 61 62 63 64 65 66 67 68 69 ' +
      '70 71 72 73 74 75 76 77 78 79 80 81',
      '0 1 2 3 4 5 6 7 8 9 10 11 12 13',
      '0 1 2 3 4 5 6 7 8 9 10 11 12 16 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40 41' +
      ' 42 43 44 45 46 47 48 49 50 51 52 53 54 55 56 57 58 59')),
    (Selector: ':dir(rtl)'; Answers: (
      '',
      '',
      '13 14 15 17 18')),
    (Selector: ':fullscreen'; Answers: (
      '',
      '',
      '')),
    (Selector: ':modal'; Answers: (
      '',
      '',
      '')),
    (Selector: ':popover-open'; Answers: (
      '',
      '',
      '')),
    (Selector: ':autofill'; Answers: (
      '',
      '',
      '')),
    (Selector: ':scope'; Answers: (
      '0',
      '0',
      '0')),
    (Selector: ':scope > *'; Answers: (
      '1 2',
      '1 2',
      '1 5')),
    (Selector: 'body :not(div)'; Answers: (
      '3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38' +
      ' 39 40 41 42 43 44 45 46 47 48 49 50 51 52 53 54 55 56 57 58 59 60 61 62 63 64 65 66 67 68 69 70 71 ' +
      '72 73 74 75 76 77 79 81',
      '3 4 6 7 8 9 10 11 12 13',
      '7 8 9 10 11 12 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 38 39 40 41 42 4' +
      '3 44 45 46 47 48 49 50 51 52 54 55 56 57 58 59')),
    (Selector: 'div p'; Answers: (
      '79 81',
      '',
      '7 10 18 19 38 39 56')),
    (Selector: 'div > p'; Answers: (
      '79 81',
      '',
      '7 10 18 19 38 39')),
    (Selector: 'p + p'; Answers: (
      '',
      '4',
      '10 19 39')),
    (Selector: 'p ~ p'; Answers: (
      '',
      '4',
      '10 19 39')),
    (Selector: '* > * > *'; Answers: (
      '3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38' +
      ' 39 40 41 42 43 44 45 46 47 48 49 50 51 52 53 54 55 56 57 58 59 60 61 62 63 64 65 66 67 68 69 70 71 ' +
      '72 73 74 75 76 77 78 79 80 81',
      '3 4 5 6 7 8 9 10 11 12 13',
      '2 3 4 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38' +
      ' 39 40 41 42 43 44 45 46 47 48 49 50 51 52 53 54 55 56 57 58 59')),
    (Selector: 'div ~ *'; Answers: (
      '',
      '8',
      '13 20 27 37 40 45 47 48 49 50 53 58 59')),
    (Selector: 'div + *'; Answers: (
      '',
      '8',
      '13 20 40 58')),
    (Selector: '[id]'; Answers: (
      '3 39',
      '3 4 6 9',
      '6 7 41')),
    (Selector: '[class~="a"]'; Answers: (
      '',
      '',
      '5 6 40')),
    (Selector: '[id^="t"]'; Answers: (
      '',
      '4 9',
      '6')),
    (Selector: '[id$="t"]'; Answers: (
      '',
      '3 4 9',
      '7')),
    (Selector: '[id*="e"]'; Answers: (
      '',
      '3 4 6',
      '7')),
    (Selector: '[lang'; Answers: (
      '',
      '',
      '0 10 37 39')),
    (Selector: '="en"]'; Answers: (
      '-',
      '-',
      '-')),
    (Selector: '[id="Test" i]'; Answers: (
      '',
      '3 4',
      '7')),
    (Selector: '[type="TEXT"]'; Answers: (
      '26',
      '',
      '')),
    (Selector: '[type="text" s]'; Answers: (
      '-',
      '-',
      '-')),
    (Selector: '[dir]'; Answers: (
      '',
      '',
      '13 18 19')),
    (Selector: ':is(div, span) > :is(p, a)'; Answers: (
      '79 81',
      '',
      '7 10 18 19 38 39')),
    (Selector: ':where(body) *'; Answers: (
      '3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38' +
      ' 39 40 41 42 43 44 45 46 47 48 49 50 51 52 53 54 55 56 57 58 59 60 61 62 63 64 65 66 67 68 69 70 71 ' +
      '72 73 74 75 76 77 78 79 80 81',
      '3 4 5 6 7 8 9 10 11 12 13',
      '6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40' +
      ' 41 42 43 44 45 46 47 48 49 50 51 52 53 54 55 56 57 58 59')),
    (Selector: ':has(> div)'; Answers: (
      '2 78',
      '2',
      '5')),
    (Selector: ':has(p)'; Answers: (
      '0 2 78 80',
      '0 2',
      '0 5 6 13 37 40 43 50 53 54 55')),
    (Selector: ':has(+ *)'; Answers: (
      '1 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 36 37 38 ' +
      '39 41 42 43 45 47 48 52 54 56 57 58 61 62 64 65 67 69 70 72 74 75 76 77 79',
      '1 3 4 5 9',
      '1 2 3 6 7 8 11 13 14 15 16 17 18 20 21 22 23 24 25 27 29 30 31 34 35 37 38 40 41 42 45 47 48 49 50 5' +
      '1 53 56 58')),
    (Selector: ':has(~ div)'; Answers: (
      '3 36 37 38 39 41 42 52 54 56 61 64 67 69 72 74 75 76 77 79',
      '3 4',
      '6 13 20 27 37 40 45 47 48 49 50')),
    (Selector: ':has(> * > *)'; Answers: (
      '0 2 42 56 78',
      '0 2 5 8 10 11',
      '0 5 6 27 28 40 53 54')),
    (Selector: ':has(:checked)'; Answers: (
      '0 2 3 39 42 48 56 61 64 69 72',
      '',
      '')),
    (Selector: ':has(+ * span)'; Answers: (
      '',
      '',
      '1 6')),
    (Selector: ':has(~ * > *)'; Answers: (
      '1 3 36 37 38 39 41 42 43 45 47 48 52 54 56 57 58 61 64 67 69 72 74 75 76 77 79',
      '1 3 4 5 9',
      '1 6 7 13 20 27 29 37 40 41 42 45 47 48 49 50')),
    (Selector: ':not(:has(*))'; Answers: (
      '1 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38' +
      ' 40 41 44 46 47 49 51 53 55 57 58 60 62 63 65 66 68 70 71 73 74 75 76 77 79 81',
      '1 3 4 7 9 13',
      '2 3 4 8 9 11 12 14 15 16 17 18 19 21 22 23 24 25 26 30 31 32 34 35 36 38 39 41 42 44 46 47 48 49 51 ' +
      '52 56 57 58 59')),
    (Selector: 'div:has(:is(a, p) b)'; Answers: (
      '',
      '',
      '6')),
    (Selector: 'form :invalid'; Answers: (
      '4 7 10 12 13 14 16 19 21 33',
      '7',
      '')),
    (Selector: 'fieldset:valid'; Answers: (
      '42 50 54',
      '',
      '')),
    (Selector: 'form:valid'; Answers: (
      '',
      '9',
      '')),
    (Selector: 'option:checked'; Answers: (
      '40 49 58 63 65 66 70 73',
      '',
      '')),
    (Selector: 'select > option:nth-child(2)'; Answers: (
      '58 63 66 71',
      '',
      '')),
    (Selector: ':paused'; Answers: (
      '-',
      '-',
      '-')),
    (Selector: ':muted'; Answers: (
      '-',
      '-',
      '-')),
    (Selector: ':playing'; Answers: (
      '-',
      '-',
      '-')),
    (Selector: '*'; Answers: (
      '0 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36' +
      ' 37 38 39 40 41 42 43 44 45 46 47 48 49 50 51 52 53 54 55 56 57 58 59 60 61 62 63 64 65 66 67 68 69 ' +
      '70 71 72 73 74 75 76 77 78 79 80 81',
      '0 1 2 3 4 5 6 7 8 9 10 11 12 13',
      '0 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36' +
      ' 37 38 39 40 41 42 43 44 45 46 47 48 49 50 51 52 53 54 55 56 57 58 59')),
    (Selector: 'li:nth-child(even)'; Answers: (
      '',
      '',
      '22 24 26')),
    (Selector: 'td:nth-child(n+2)'; Answers: (
      '',
      '',
      '31 32 35 36')),
    (Selector: 'tr:nth-last-child(-n+3) td'; Answers: (
      '',
      '12',
      '30 31 32 34 35 36')),
    (Selector: ':not(:first-child):not(:last-child)'; Answers: (
      '5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 36 37 38 39 41 ' +
      '42 45 47 48 52 54 56 58 61 64 67 69 72 74 75 76 77',
      '4 5',
      '3 13 15 16 17 18 20 22 23 24 25 27 31 35 37 40 42 45 47 48 49 50 53 58')),
    (Selector: 'input:not([type])'; Answers: (
      '4 5 27 29 41 44 46 47 53 55',
      '7',
      '')),
    (Selector: 'svg *'; Answers: (
      '',
      '',
      '41 42 43 44')),
    (Selector: 'linearGradient'; Answers: (
      '',
      '',
      '41')),
    (Selector: 'lineargradient'; Answers: (
      '',
      '',
      '41')),
    (Selector: '[viewbox]'; Answers: (
      '',
      '',
      '40')),
    (Selector: '[viewBox]'; Answers: (
      '',
      '',
      '40')),
    (Selector: 'math *'; Answers: (
      '',
      '',
      '46')),
    (Selector: 'html'; Answers: (
      '0',
      '0',
      '0')),
    (Selector: 'body'; Answers: (
      '2',
      '2',
      '5')),
    (Selector: 'head > *'; Answers: (
      '',
      '',
      '2 3 4')),
    (Selector: ':not(*)'; Answers: (
      '',
      '',
      '')),
    (Selector: ':-webkit-any(p, div)'; Answers: (
      '78 79 80 81',
      '3 4 5',
      '6 7 10 13 18 19 37 38 39 44 52 53 56')),
    (Selector: ':-webkit-any-link'; Answers: (
      '',
      '',
      '8 42')),
    (Selector: 'html:has(form) input'; Answers: (
      '4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 32 36 37 38 41 44 46 47 53 5' +
      '5',
      '7 13',
      '')),
    (Selector: '.a'; Answers: (
      '',
      '',
      '5 6 40')),
    (Selector: '.A'; Answers: (
      '',
      '',
      '')),
    (Selector: '.a.b'; Answers: (
      '',
      '',
      '5')),
    (Selector: '.ABC'; Answers: (
      '',
      '2 3',
      '')),
    (Selector: '#Test'; Answers: (
      '',
      '3 4',
      '7')),
    (Selector: '#test'; Answers: (
      '',
      '3 4',
      '')),
    (Selector: '.a.c'; Answers: (
      '',
      '',
      '6')),
    (Selector: 'svg|a'; Answers: (
      '-',
      '-',
      '-')),
    (Selector: '*|a'; Answers: (
      '',
      '',
      '8 9 42')),
    (Selector: '.d'; Answers: (
      '',
      '',
      '6')),
    (Selector: '[data-a~="two"]'; Answers: (
      '',
      '',
      '53')),
    (Selector: '[data-a~="one two"]'; Answers: (
      '',
      '',
      '')),
    (Selector: '[data-b=""]'; Answers: (
      '',
      '',
      '53')),
    (Selector: '[data-b^=""]'; Answers: (
      '',
      '',
      '')),
    (Selector: '[title|="Test"]'; Answers: (
      '',
      '',
      '53')),
    (Selector: '[title|="test" i]'; Answers: (
      '',
      '',
      '53')),
    (Selector: '[title$="-X"]'; Answers: (
      '',
      '',
      '')),
    (Selector: '[title$="-X" i]'; Answers: (
      '',
      '',
      '53')),
    (Selector: '[xml\:lang]'; Answers: (
      '',
      '',
      '38')),
    (Selector: '[*|lang]'; Answers: (
      '',
      '',
      '0 10 37 39')),
    (Selector: ':lang(en-GB)'; Answers: (
      '',
      '',
      '0 1 2 3 4 5 6 7 8 9 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 40 41 42' +
      ' 43 44 45 46 47 48 49 50 51 52 53 54 55 56 57 58 59')),
    (Selector: ':lang(nl)'; Answers: (
      '',
      '',
      '')),
    (Selector: ':lang(de-at)'; Answers: (
      '',
      '',
      '10 11 12')),
    (Selector: ':lang(fr-CA)'; Answers: (
      '',
      '',
      '39')),
    (Selector: 'li.x:nth-child(4n)'; Answers: (
      '',
      '',
      '24')),
    (Selector: ':nth-child(even of .x)'; Answers: (
      '',
      '',
      '24')),
    (Selector: ':nth-last-child(1 of .x)'; Answers: (
      '',
      '',
      '26')),
    (Selector: 'li:nth-child(3n - 1)'; Answers: (
      '',
      '',
      '22 25')),
    (Selector: 'ul > :nth-last-of-type(-n+2)'; Answers: (
      '',
      '',
      '25 26')),
    (Selector: 'body > div:has(section > p + h2)'; Answers: (
      '',
      '',
      '53')),
    (Selector: 'section section p'; Answers: (
      '',
      '',
      '56')),
    (Selector: 'section > section > p'; Answers: (
      '',
      '',
      '56')),
    (Selector: 'div section > p'; Answers: (
      '',
      '',
      '56')),
    (Selector: ':has(> section > section)'; Answers: (
      '',
      '',
      '53')),
    (Selector: 'body:has(video)'; Answers: (
      '',
      '',
      '5')),
    (Selector: 'p:has(+ p[lang])'; Answers: (
      '',
      '',
      '7 38')),
    (Selector: 'p:not(.deep, [lang])'; Answers: (
      '79 81',
      '3 4',
      '7 18 19 38 44 52')),
    (Selector: ':is()'; Answers: (
      '',
      '',
      '')),
    (Selector: 'p:is(:not(div *))'; Answers: (
      '',
      '3 4',
      '44 52')),
    (Selector: 'form input:invalid + input'; Answers: (
      '5 8 11 13 14 15 17 20 22',
      '',
      '')),
    (Selector: 'fieldset:invalid'; Answers: (
      '52',
      '',
      '')),
    (Selector: 'fieldset :disabled'; Answers: (
      '46 47 48 49 50 51',
      '',
      '')),
    (Selector: 'fieldset > legend :enabled'; Answers: (
      '44',
      '',
      '')),
    (Selector: 'form :default'; Answers: (
      '20 22 23 30',
      '',
      '')),
    (Selector: ':root > body > :last-child'; Answers: (
      '78',
      '8',
      '59')),
    (Selector: 'td:first-child + td + td'; Answers: (
      '',
      '',
      '32 36')),
    (Selector: 'li:not(.x) + .x ~ .x'; Answers: (
      '',
      '',
      '24 26')),
    (Selector: 'table tr:only-child'; Answers: (
      '',
      '11',
      '')),
    (Selector: ':-webkit-any(ul, table) :first-child'; Answers: (
      '',
      '9 11 12 13',
      '21 28 29 30 34')),
    (Selector: '::before'; Answers: (
      '',
      '',
      '')),
    (Selector: 'p::first-line'; Answers: (
      '',
      '',
      '')),
    (Selector: '::part(x)'; Answers: (
      '',
      '',
      '')),
    (Selector: ':host'; Answers: (
      '',
      '',
      '')),
    (Selector: '&'; Answers: (
      '0',
      '0',
      '0')),
    (Selector: '&.a'; Answers: (
      '',
      '',
      '')));
