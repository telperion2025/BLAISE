{ Made by tools/html5lib.py; do not edit. The tests of the web-platform-tests project for reading
  HTML, which come from html5lib. Copyright (c) web-platform-tests contributors and
  (c) 2006-2013 James Graham, Geoffrey Sneddon and others. BSD and MIT licences, see
  licences/web-platform-tests.txt and licences/html5lib-tests.txt. }
  kHtml5libTests: array[0..1751] of THtml5libTest = (
    (Name: 'adoption01 1'; Container: '';
      Input: '<a><p></a></p>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <a>'#10'|     <p>'#10'|       <a>'),
    (Name: 'adoption01 2'; Container: '';
      Input: '<a>1<p>2</a>3</p>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <a>'#10'|       "1"'#10'|     <p>'#10 +
      '|       <a>'#10'|         "2"'#10'|       "3"'),
    (Name: 'adoption01 3'; Container: '';
      Input: '<a>1<button>2</a>3</button>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <a>'#10'|       "1"'#10'|     <button' +
      '>'#10'|       <a>'#10'|         "2"'#10'|       "3"'),
    (Name: 'adoption01 4'; Container: '';
      Input: '<a>1<b>2</a>3</b>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <a>'#10'|       "1"'#10'|       <b>'#10 +
      '|         "2"'#10'|     <b>'#10'|       "3"'),
    (Name: 'adoption01 5'; Container: '';
      Input: '<a>1<div>2<div>3</a>4</div>5</div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <a>'#10'|       "1"'#10'|     <div>'#10 +
      '|       <a>'#10'|         "2"'#10'|       <div>'#10'|         <a>'#10'|           "3"'#10'|         ' +
      '"4"'#10'|       "5"'),
    (Name: 'adoption01 6'; Container: '';
      Input: '<table><a>1<p>2</a>3</p>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <a>'#10'|       "1"'#10'|     <p>'#10 +
      '|       <a>'#10'|         "2"'#10'|       "3"'#10'|     <table>'),
    (Name: 'adoption01 7'; Container: '';
      Input: '<b><b><a><p></a>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <b>'#10'|       <b>'#10'|         <a>' +
      #10'|         <p>'#10'|           <a>'),
    (Name: 'adoption01 8'; Container: '';
      Input: '<b><a><b><p></a>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <b>'#10'|       <a>'#10'|         <b>' +
      #10'|       <b>'#10'|         <p>'#10'|           <a>'),
    (Name: 'adoption01 9'; Container: '';
      Input: '<a><b><b><p></a>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <a>'#10'|       <b>'#10'|         <b>' +
      #10'|     <b>'#10'|       <b>'#10'|         <p>'#10'|           <a>'),
    (Name: 'adoption01 10'; Container: '';
      Input: '<p>1<s id="A">2<b id="B">3</p>4</s>5</b>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|       "1"'#10'|       <s>'#10 +
      '|         id="A"'#10'|         "2"'#10'|         <b>'#10'|           id="B"'#10'|           "3"'#10'|' +
      '     <s>'#10'|       id="A"'#10'|       <b>'#10'|         id="B"'#10'|         "4"'#10'|     <b>'#10 +
      '|       id="B"'#10'|       "5"'),
    (Name: 'adoption01 11'; Container: '';
      Input: '<table><a>1<td>2</td>3</table>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <a>'#10'|       "1"'#10'|     <a>'#10 +
      '|       "3"'#10'|     <table>'#10'|       <tbody>'#10'|         <tr>'#10'|           <td>'#10'|     ' +
      '        "2"'),
    (Name: 'adoption01 12'; Container: '';
      Input: '<table>A<td>B</td>C</table>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "AC"'#10'|     <table>'#10'|       <t' +
      'body>'#10'|         <tr>'#10'|           <td>'#10'|             "B"'),
    (Name: 'adoption01 13'; Container: '';
      Input: '<a><svg><tr><input></a>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <a>'#10'|       <svg svg>'#10'|      ' +
      '   <svg tr>'#10'|           <svg input>'),
    (Name: 'adoption01 14'; Container: '';
      Input: '<div><a><b><div><div><div><div><div><div><div><div><div><div></a>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       <a>'#10'|         <' +
      'b>'#10'|       <b>'#10'|         <div>'#10'|           <a>'#10'|           <div>'#10'|             <' +
      'a>'#10'|             <div>'#10'|               <a>'#10'|               <div>'#10'|                 <' +
      'a>'#10'|                 <div>'#10'|                   <a>'#10'|                   <div>'#10'|      ' +
      '               <a>'#10'|                     <div>'#10'|                       <a>'#10'|            ' +
      '           <div>'#10'|                         <a>'#10'|                           <div>'#10'|      ' +
      '                       <div>'),
    (Name: 'adoption01 15'; Container: '';
      Input: '<div><a><b><u><i><code><div></a>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       <a>'#10'|         <' +
      'b>'#10'|           <u>'#10'|             <i>'#10'|               <code>'#10'|       <u>'#10'|       ' +
      '  <i>'#10'|           <code>'#10'|             <div>'#10'|               <a>'),
    (Name: 'adoption01 16'; Container: '';
      Input: '<b><b><b><b>x</b></b></b></b>y';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <b>'#10'|       <b>'#10'|         <b>' +
      #10'|           <b>'#10'|             "x"'#10'|     "y"'),
    (Name: 'adoption01 17'; Container: '';
      Input: '<p><b><b><b><b><p>x';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|       <b>'#10'|         <b>' +
      #10'|           <b>'#10'|             <b>'#10'|     <p>'#10'|       <b>'#10'|         <b>'#10'|      ' +
      '     <b>'#10'|             "x"'),
    (Name: 'adoption02 1'; Container: '';
      Input: '<b>1<i>2<p>3</b>4';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <b>'#10'|       "1"'#10'|       <i>'#10 +
      '|         "2"'#10'|     <i>'#10'|       <p>'#10'|         <b>'#10'|           "3"'#10'|         "4"'),
    (Name: 'adoption02 2'; Container: '';
      Input: '<a><div><style></style><address><a>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <a>'#10'|     <div>'#10'|       <a>'#10 +
      '|         <style>'#10'|       <address>'#10'|         <a>'#10'|         <a>'),
    (Name: 'blocks 1'; Container: '';
      Input: '<!doctype html><p>foo<address>bar<p>baz';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' "foo"'#10'|     <address>'#10'|       "bar"'#10'|       <p>'#10'|         "baz"'),
    (Name: 'blocks 2'; Container: '';
      Input: '<!doctype html><address><p>foo</address>bar';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <address>'#10'|' +
      '       <p>'#10'|         "foo"'#10'|     "bar"'),
    (Name: 'blocks 3'; Container: '';
      Input: '<!doctype html><p>foo<article>bar<p>baz';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' "foo"'#10'|     <article>'#10'|       "bar"'#10'|       <p>'#10'|         "baz"'),
    (Name: 'blocks 4'; Container: '';
      Input: '<!doctype html><article><p>foo</article>bar';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <article>'#10'|' +
      '       <p>'#10'|         "foo"'#10'|     "bar"'),
    (Name: 'blocks 5'; Container: '';
      Input: '<!doctype html><p>foo<aside>bar<p>baz';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' "foo"'#10'|     <aside>'#10'|       "bar"'#10'|       <p>'#10'|         "baz"'),
    (Name: 'blocks 6'; Container: '';
      Input: '<!doctype html><aside><p>foo</aside>bar';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <aside>'#10'|  ' +
      '     <p>'#10'|         "foo"'#10'|     "bar"'),
    (Name: 'blocks 7'; Container: '';
      Input: '<!doctype html><p>foo<blockquote>bar<p>baz';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' "foo"'#10'|     <blockquote>'#10'|       "bar"'#10'|       <p>'#10'|         "baz"'),
    (Name: 'blocks 8'; Container: '';
      Input: '<!doctype html><blockquote><p>foo</blockquote>bar';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <blockquote>'#10 +
      '|       <p>'#10'|         "foo"'#10'|     "bar"'),
    (Name: 'blocks 9'; Container: '';
      Input: '<!doctype html><p>foo<center>bar<p>baz';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' "foo"'#10'|     <center>'#10'|       "bar"'#10'|       <p>'#10'|         "baz"'),
    (Name: 'blocks 10'; Container: '';
      Input: '<!doctype html><center><p>foo</center>bar';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <center>'#10'| ' +
      '      <p>'#10'|         "foo"'#10'|     "bar"'),
    (Name: 'blocks 11'; Container: '';
      Input: '<!doctype html><p>foo<details>bar<p>baz';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' "foo"'#10'|     <details>'#10'|       "bar"'#10'|       <p>'#10'|         "baz"'),
    (Name: 'blocks 12'; Container: '';
      Input: '<!doctype html><details><p>foo</details>bar';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <details>'#10'|' +
      '       <p>'#10'|         "foo"'#10'|     "bar"'),
    (Name: 'blocks 13'; Container: '';
      Input: '<!doctype html><p>foo<dialog>bar<p>baz';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' "foo"'#10'|     <dialog>'#10'|       "bar"'#10'|       <p>'#10'|         "baz"'),
    (Name: 'blocks 14'; Container: '';
      Input: '<!doctype html><dialog><p>foo</dialog>bar';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <dialog>'#10'| ' +
      '      <p>'#10'|         "foo"'#10'|     "bar"'),
    (Name: 'blocks 15'; Container: '';
      Input: '<!doctype html><p>foo<dir>bar<p>baz';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' "foo"'#10'|     <dir>'#10'|       "bar"'#10'|       <p>'#10'|         "baz"'),
    (Name: 'blocks 16'; Container: '';
      Input: '<!doctype html><dir><p>foo</dir>bar';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <dir>'#10'|    ' +
      '   <p>'#10'|         "foo"'#10'|     "bar"'),
    (Name: 'blocks 17'; Container: '';
      Input: '<!doctype html><p>foo<div>bar<p>baz';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' "foo"'#10'|     <div>'#10'|       "bar"'#10'|       <p>'#10'|         "baz"'),
    (Name: 'blocks 18'; Container: '';
      Input: '<!doctype html><div><p>foo</div>bar';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|    ' +
      '   <p>'#10'|         "foo"'#10'|     "bar"'),
    (Name: 'blocks 19'; Container: '';
      Input: '<!doctype html><p>foo<dl>bar<p>baz';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' "foo"'#10'|     <dl>'#10'|       "bar"'#10'|       <p>'#10'|         "baz"'),
    (Name: 'blocks 20'; Container: '';
      Input: '<!doctype html><dl><p>foo</dl>bar';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <dl>'#10'|     ' +
      '  <p>'#10'|         "foo"'#10'|     "bar"'),
    (Name: 'blocks 21'; Container: '';
      Input: '<!doctype html><p>foo<fieldset>bar<p>baz';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' "foo"'#10'|     <fieldset>'#10'|       "bar"'#10'|       <p>'#10'|         "baz"'),
    (Name: 'blocks 22'; Container: '';
      Input: '<!doctype html><fieldset><p>foo</fieldset>bar';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <fieldset>'#10'|' +
      '       <p>'#10'|         "foo"'#10'|     "bar"'),
    (Name: 'blocks 23'; Container: '';
      Input: '<!doctype html><p>foo<figcaption>bar<p>baz';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' "foo"'#10'|     <figcaption>'#10'|       "bar"'#10'|       <p>'#10'|         "baz"'),
    (Name: 'blocks 24'; Container: '';
      Input: '<!doctype html><figcaption><p>foo</figcaption>bar';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <figcaption>'#10 +
      '|       <p>'#10'|         "foo"'#10'|     "bar"'),
    (Name: 'blocks 25'; Container: '';
      Input: '<!doctype html><p>foo<figure>bar<p>baz';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' "foo"'#10'|     <figure>'#10'|       "bar"'#10'|       <p>'#10'|         "baz"'),
    (Name: 'blocks 26'; Container: '';
      Input: '<!doctype html><figure><p>foo</figure>bar';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <figure>'#10'| ' +
      '      <p>'#10'|         "foo"'#10'|     "bar"'),
    (Name: 'blocks 27'; Container: '';
      Input: '<!doctype html><p>foo<footer>bar<p>baz';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' "foo"'#10'|     <footer>'#10'|       "bar"'#10'|       <p>'#10'|         "baz"'),
    (Name: 'blocks 28'; Container: '';
      Input: '<!doctype html><footer><p>foo</footer>bar';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <footer>'#10'| ' +
      '      <p>'#10'|         "foo"'#10'|     "bar"'),
    (Name: 'blocks 29'; Container: '';
      Input: '<!doctype html><p>foo<header>bar<p>baz';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' "foo"'#10'|     <header>'#10'|       "bar"'#10'|       <p>'#10'|         "baz"'),
    (Name: 'blocks 30'; Container: '';
      Input: '<!doctype html><header><p>foo</header>bar';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <header>'#10'| ' +
      '      <p>'#10'|         "foo"'#10'|     "bar"'),
    (Name: 'blocks 31'; Container: '';
      Input: '<!doctype html><p>foo<hgroup>bar<p>baz';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' "foo"'#10'|     <hgroup>'#10'|       "bar"'#10'|       <p>'#10'|         "baz"'),
    (Name: 'blocks 32'; Container: '';
      Input: '<!doctype html><hgroup><p>foo</hgroup>bar';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <hgroup>'#10'| ' +
      '      <p>'#10'|         "foo"'#10'|     "bar"'),
    (Name: 'blocks 33'; Container: '';
      Input: '<!doctype html><p>foo<listing>bar<p>baz';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' "foo"'#10'|     <listing>'#10'|       "bar"'#10'|       <p>'#10'|         "baz"'),
    (Name: 'blocks 34'; Container: '';
      Input: '<!doctype html><listing><p>foo</listing>bar';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <listing>'#10'|' +
      '       <p>'#10'|         "foo"'#10'|     "bar"'),
    (Name: 'blocks 35'; Container: '';
      Input: '<!doctype html><p>foo<menu>bar<p>baz';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' "foo"'#10'|     <menu>'#10'|       "bar"'#10'|       <p>'#10'|         "baz"'),
    (Name: 'blocks 36'; Container: '';
      Input: '<!doctype html><menu><p>foo</menu>bar';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <menu>'#10'|   ' +
      '    <p>'#10'|         "foo"'#10'|     "bar"'),
    (Name: 'blocks 37'; Container: '';
      Input: '<!doctype html><p>foo<nav>bar<p>baz';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' "foo"'#10'|     <nav>'#10'|       "bar"'#10'|       <p>'#10'|         "baz"'),
    (Name: 'blocks 38'; Container: '';
      Input: '<!doctype html><nav><p>foo</nav>bar';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <nav>'#10'|    ' +
      '   <p>'#10'|         "foo"'#10'|     "bar"'),
    (Name: 'blocks 39'; Container: '';
      Input: '<!doctype html><p>foo<ol>bar<p>baz';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' "foo"'#10'|     <ol>'#10'|       "bar"'#10'|       <p>'#10'|         "baz"'),
    (Name: 'blocks 40'; Container: '';
      Input: '<!doctype html><ol><p>foo</ol>bar';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <ol>'#10'|     ' +
      '  <p>'#10'|         "foo"'#10'|     "bar"'),
    (Name: 'blocks 41'; Container: '';
      Input: '<!doctype html><p>foo<pre>bar<p>baz';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' "foo"'#10'|     <pre>'#10'|       "bar"'#10'|       <p>'#10'|         "baz"'),
    (Name: 'blocks 42'; Container: '';
      Input: '<!doctype html><pre><p>foo</pre>bar';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <pre>'#10'|    ' +
      '   <p>'#10'|         "foo"'#10'|     "bar"'),
    (Name: 'blocks 43'; Container: '';
      Input: '<!doctype html><p>foo<section>bar<p>baz';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' "foo"'#10'|     <section>'#10'|       "bar"'#10'|       <p>'#10'|         "baz"'),
    (Name: 'blocks 44'; Container: '';
      Input: '<!doctype html><section><p>foo</section>bar';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <section>'#10'|' +
      '       <p>'#10'|         "foo"'#10'|     "bar"'),
    (Name: 'blocks 45'; Container: '';
      Input: '<!doctype html><p>foo<summary>bar<p>baz';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' "foo"'#10'|     <summary>'#10'|       "bar"'#10'|       <p>'#10'|         "baz"'),
    (Name: 'blocks 46'; Container: '';
      Input: '<!doctype html><summary><p>foo</summary>bar';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <summary>'#10'|' +
      '       <p>'#10'|         "foo"'#10'|     "bar"'),
    (Name: 'blocks 47'; Container: '';
      Input: '<!doctype html><p>foo<ul>bar<p>baz';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' "foo"'#10'|     <ul>'#10'|       "bar"'#10'|       <p>'#10'|         "baz"'),
    (Name: 'blocks 48'; Container: '';
      Input: '<!doctype html><ul><p>foo</ul>bar';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <ul>'#10'|     ' +
      '  <p>'#10'|         "foo"'#10'|     "bar"'),
    (Name: 'comments01 1'; Container: '';
      Input: 'FOO<!-- BAR -->BAZ';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO"'#10'|     <!--  BAR  -->'#10'| ' +
      '    "BAZ"'),
    (Name: 'comments01 2'; Container: '';
      Input: 'FOO<!-- BAR --!>BAZ';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO"'#10'|     <!--  BAR  -->'#10'| ' +
      '    "BAZ"'),
    (Name: 'comments01 3'; Container: '';
      Input: 'FOO<!-- BAR --! >BAZ';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO"'#10'|     <!--  BAR --! >BAZ --' +
      '>'),
    (Name: 'comments01 4'; Container: '';
      Input: 'FOO<!-- BAR --!'#10'>BAZ';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO"'#10'|     <!--  BAR --!'#10'>BA' +
      'Z -->'),
    (Name: 'comments01 5'; Container: '';
      Input: 'FOO<!-- BAR --   >BAZ';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO"'#10'|     <!--  BAR --   >BAZ -' +
      '->'),
    (Name: 'comments01 6'; Container: '';
      Input: 'FOO<!-- BAR -- <QUX> -- MUX -->BAZ';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO"'#10'|     <!--  BAR -- <QUX> --' +
      ' MUX  -->'#10'|     "BAZ"'),
    (Name: 'comments01 7'; Container: '';
      Input: 'FOO<!-- BAR -- <QUX> -- MUX --!>BAZ';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO"'#10'|     <!--  BAR -- <QUX> --' +
      ' MUX  -->'#10'|     "BAZ"'),
    (Name: 'comments01 8'; Container: '';
      Input: 'FOO<!-- BAR -- <QUX> -- MUX -- >BAZ';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO"'#10'|     <!--  BAR -- <QUX> --' +
      ' MUX -- >BAZ -->'),
    (Name: 'comments01 9'; Container: '';
      Input: 'FOO<!---->BAZ';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO"'#10'|     <!--  -->'#10'|     "' +
      'BAZ"'),
    (Name: 'comments01 10'; Container: '';
      Input: 'FOO<!--->BAZ';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO"'#10'|     <!--  -->'#10'|     "' +
      'BAZ"'),
    (Name: 'comments01 11'; Container: '';
      Input: 'FOO<!-->BAZ';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO"'#10'|     <!--  -->'#10'|     "' +
      'BAZ"'),
    (Name: 'comments01 12'; Container: '';
      Input: '<?xml version="1.0">Hi';
      Tree: '#document'#10'| <!-- ?xml version="1.0" -->'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "Hi' +
      '"'),
    (Name: 'comments01 13'; Container: '';
      Input: '<?xml version="1.0">';
      Tree: '#document'#10'| <!-- ?xml version="1.0" -->'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'comments01 14'; Container: '';
      Input: '<?xml version';
      Tree: '#document'#10'| <!-- ?xml version -->'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'comments01 15'; Container: '';
      Input: 'FOO<!----->BAZ';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO"'#10'|     <!-- - -->'#10'|     ' +
      '"BAZ"'),
    (Name: 'comments01 16'; Container: '';
      Input: '<html><!-- comment --><title>Comment before head</title>';
      Tree: '#document'#10'| <html>'#10'|   <!--  comment  -->'#10'|   <head>'#10'|     <title>'#10'|       "Comm' +
      'ent before head"'#10'|   <body>'),
    (Name: 'doctype01 1'; Container: '';
      Input: '<!DOCTYPE html>Hello';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "Hello"'),
    (Name: 'doctype01 2'; Container: '';
      Input: '<!dOctYpE HtMl>Hello';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "Hello"'),
    (Name: 'doctype01 3'; Container: '';
      Input: '<!DOCTYPEhtml>Hello';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "Hello"'),
    (Name: 'doctype01 4'; Container: '';
      Input: '<!DOCTYPE>Hello';
      Tree: '#document'#10'| <!DOCTYPE >'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "Hello"'),
    (Name: 'doctype01 5'; Container: '';
      Input: '<!DOCTYPE >Hello';
      Tree: '#document'#10'| <!DOCTYPE >'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "Hello"'),
    (Name: 'doctype01 6'; Container: '';
      Input: '<!DOCTYPE potato>Hello';
      Tree: '#document'#10'| <!DOCTYPE potato>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "Hello"'),
    (Name: 'doctype01 7'; Container: '';
      Input: '<!DOCTYPE potato >Hello';
      Tree: '#document'#10'| <!DOCTYPE potato>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "Hello"'),
    (Name: 'doctype01 8'; Container: '';
      Input: '<!DOCTYPE potato taco>Hello';
      Tree: '#document'#10'| <!DOCTYPE potato>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "Hello"'),
    (Name: 'doctype01 9'; Container: '';
      Input: '<!DOCTYPE potato taco "ddd>Hello';
      Tree: '#document'#10'| <!DOCTYPE potato>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "Hello"'),
    (Name: 'doctype01 10'; Container: '';
      Input: '<!DOCTYPE potato sYstEM>Hello';
      Tree: '#document'#10'| <!DOCTYPE potato>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "Hello"'),
    (Name: 'doctype01 11'; Container: '';
      Input: '<!DOCTYPE potato sYstEM    >Hello';
      Tree: '#document'#10'| <!DOCTYPE potato>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "Hello"'),
    (Name: 'doctype01 12'; Container: '';
      Input: '<!DOCTYPE   potato       sYstEM  ggg>Hello';
      Tree: '#document'#10'| <!DOCTYPE potato>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "Hello"'),
    (Name: 'doctype01 13'; Container: '';
      Input: '<!DOCTYPE potato SYSTEM taco  >Hello';
      Tree: '#document'#10'| <!DOCTYPE potato>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "Hello"'),
    (Name: 'doctype01 14'; Container: '';
      Input: '<!DOCTYPE potato SYSTEM ''taco"''>Hello';
      Tree: '#document'#10'| <!DOCTYPE potato "" "taco"">'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "H' +
      'ello"'),
    (Name: 'doctype01 15'; Container: '';
      Input: '<!DOCTYPE potato SYSTEM "taco">Hello';
      Tree: '#document'#10'| <!DOCTYPE potato "" "taco">'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "He' +
      'llo"'),
    (Name: 'doctype01 16'; Container: '';
      Input: '<!DOCTYPE potato SYSTEM "tai''co">Hello';
      Tree: '#document'#10'| <!DOCTYPE potato "" "tai''co">'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     ' +
      '"Hello"'),
    (Name: 'doctype01 17'; Container: '';
      Input: '<!DOCTYPE potato SYSTEMtaco "ddd">Hello';
      Tree: '#document'#10'| <!DOCTYPE potato>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "Hello"'),
    (Name: 'doctype01 18'; Container: '';
      Input: '<!DOCTYPE potato grass SYSTEM taco>Hello';
      Tree: '#document'#10'| <!DOCTYPE potato>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "Hello"'),
    (Name: 'doctype01 19'; Container: '';
      Input: '<!DOCTYPE potato pUbLIc>Hello';
      Tree: '#document'#10'| <!DOCTYPE potato>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "Hello"'),
    (Name: 'doctype01 20'; Container: '';
      Input: '<!DOCTYPE potato pUbLIc >Hello';
      Tree: '#document'#10'| <!DOCTYPE potato>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "Hello"'),
    (Name: 'doctype01 21'; Container: '';
      Input: '<!DOCTYPE potato pUbLIcgoof>Hello';
      Tree: '#document'#10'| <!DOCTYPE potato>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "Hello"'),
    (Name: 'doctype01 22'; Container: '';
      Input: '<!DOCTYPE potato PUBLIC goof>Hello';
      Tree: '#document'#10'| <!DOCTYPE potato>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "Hello"'),
    (Name: 'doctype01 23'; Container: '';
      Input: '<!DOCTYPE potato PUBLIC "go''of">Hello';
      Tree: '#document'#10'| <!DOCTYPE potato "go''of" "">'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "' +
      'Hello"'),
    (Name: 'doctype01 24'; Container: '';
      Input: '<!DOCTYPE potato PUBLIC ''go''of''>Hello';
      Tree: '#document'#10'| <!DOCTYPE potato "go" "">'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "Hell' +
      'o"'),
    (Name: 'doctype01 25'; Container: '';
      Input: '<!DOCTYPE potato PUBLIC ''go:hh   of'' >Hello';
      Tree: '#document'#10'| <!DOCTYPE potato "go:hh   of" "">'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|  ' +
      '   "Hello"'),
    (Name: 'doctype01 26'; Container: '';
      Input: '<!DOCTYPE potato PUBLIC "W3C-//dfdf" SYSTEM ggg>Hello';
      Tree: '#document'#10'| <!DOCTYPE potato "W3C-//dfdf" "">'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|  ' +
      '   "Hello"'),
    (Name: 'doctype01 27'; Container: '';
      Input: '<!DOCTYPE HTML PUBLIC "-//W3C//DTD HTML 4.01//EN"'#10'   "http://www.w3.org/TR/html4/strict.dtd">Hel' +
      'lo';
      Tree: '#document'#10'| <!DOCTYPE html "-//W3C//DTD HTML 4.01//EN" "http://www.w3.org/TR/html4/strict.dtd">'#10 +
      '| <html>'#10'|   <head>'#10'|   <body>'#10'|     "Hello"'),
    (Name: 'doctype01 28'; Container: '';
      Input: '<!DOCTYPE ...>Hello';
      Tree: '#document'#10'| <!DOCTYPE ...>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "Hello"'),
    (Name: 'doctype01 29'; Container: '';
      Input: '<!DOCTYPE html PUBLIC "-//W3C//DTD XHTML 1.0 Transitional//EN"'#10'"http://www.w3.org/TR/xhtml1/DTD/' +
      'xhtml1-transitional.dtd">';
      Tree: '#document'#10'| <!DOCTYPE html "-//W3C//DTD XHTML 1.0 Transitional//EN" "http://www.w3.org/TR/xhtml1' +
      '/DTD/xhtml1-transitional.dtd">'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'doctype01 30'; Container: '';
      Input: '<!DOCTYPE html PUBLIC "-//W3C//DTD XHTML 1.0 Frameset//EN"'#10'"http://www.w3.org/TR/xhtml1/DTD/xhtm' +
      'l1-frameset.dtd">';
      Tree: '#document'#10'| <!DOCTYPE html "-//W3C//DTD XHTML 1.0 Frameset//EN" "http://www.w3.org/TR/xhtml1/DTD' +
      '/xhtml1-frameset.dtd">'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'doctype01 31'; Container: '';
      Input: '<!DOCTYPE root-element [SYSTEM OR PUBLIC FPI] "uri" [ '#10'<!-- internal declarations -->'#10']>';
      Tree: '#document'#10'| <!DOCTYPE root-element>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "]>"'),
    (Name: 'doctype01 32'; Container: '';
      Input: '<!DOCTYPE html PUBLIC'#10'  "-//WAPFORUM//DTD XHTML Mobile 1.0//EN"'#10'    "http://www.wapforum.org' +
      '/DTD/xhtml-mobile10.dtd">';
      Tree: '#document'#10'| <!DOCTYPE html "-//WAPFORUM//DTD XHTML Mobile 1.0//EN" "http://www.wapforum.org/DTD/' +
      'xhtml-mobile10.dtd">'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'doctype01 33'; Container: '';
      Input: '<!DOCTYPE HTML SYSTEM "http://www.w3.org/DTD/HTML4-strict.dtd"><body><b>Mine!</b></body>';
      Tree: '#document'#10'| <!DOCTYPE html "" "http://www.w3.org/DTD/HTML4-strict.dtd">'#10'| <html>'#10'|   <he' +
      'ad>'#10'|   <body>'#10'|     <b>'#10'|       "Mine!"'),
    (Name: 'doctype01 34'; Container: '';
      Input: '<!DOCTYPE HTML PUBLIC "-//W3C//DTD HTML 4.01//EN""http://www.w3.org/TR/html4/strict.dtd">';
      Tree: '#document'#10'| <!DOCTYPE html "-//W3C//DTD HTML 4.01//EN" "http://www.w3.org/TR/html4/strict.dtd">'#10 +
      '| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'doctype01 35'; Container: '';
      Input: '<!DOCTYPE HTML PUBLIC "-//W3C//DTD HTML 4.01//EN"''http://www.w3.org/TR/html4/strict.dtd''>';
      Tree: '#document'#10'| <!DOCTYPE html "-//W3C//DTD HTML 4.01//EN" "http://www.w3.org/TR/html4/strict.dtd">'#10 +
      '| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'doctype01 36'; Container: '';
      Input: '<!DOCTYPE HTML PUBLIC"-//W3C//DTD HTML 4.01//EN"''http://www.w3.org/TR/html4/strict.dtd''>';
      Tree: '#document'#10'| <!DOCTYPE html "-//W3C//DTD HTML 4.01//EN" "http://www.w3.org/TR/html4/strict.dtd">'#10 +
      '| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'doctype01 37'; Container: '';
      Input: '<!DOCTYPE HTML PUBLIC''-//W3C//DTD HTML 4.01//EN''''http://www.w3.org/TR/html4/strict.dtd''>';
      Tree: '#document'#10'| <!DOCTYPE html "-//W3C//DTD HTML 4.01//EN" "http://www.w3.org/TR/html4/strict.dtd">'#10 +
      '| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'domjs-unsafe 1'; Container: '';
      Input: '<svg><![CDATA[foo'#10'bar]]>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|       "foo'#10'bar"'),
    (Name: 'domjs-unsafe 2'; Container: '';
      Input: '<svg><![CDATA[foo'#13'bar]]>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|       "foo'#10'bar"'),
    (Name: 'domjs-unsafe 3'; Container: '';
      Input: '<svg><![CDATA[foo'#13#10'bar]]>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|       "foo'#10'bar"'),
    (Name: 'domjs-unsafe 4'; Container: '';
      Input: '<script>a='''#0'''</script>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "a='''#239#191#189'''"'#10'|   ' +
      '<body>'),
    (Name: 'domjs-unsafe 5'; Container: '';
      Input: '<script type="data"><!--'#0'</script>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       type="data"'#10'|       "<!--'#239 +
      #191#189'"'#10'|   <body>'),
    (Name: 'domjs-unsafe 6'; Container: '';
      Input: '<script type="data"><!--foo'#0'</script>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       type="data"'#10'|       "<!--fo' +
      'o'#239#191#189'"'#10'|   <body>'),
    (Name: 'domjs-unsafe 7'; Container: '';
      Input: '<script type="data"><!-- foo-'#0'</script>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       type="data"'#10'|       "<!-- f' +
      'oo-'#239#191#189'"'#10'|   <body>'),
    (Name: 'domjs-unsafe 8'; Container: '';
      Input: '<script type="data"><!-- foo--'#0'</script>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       type="data"'#10'|       "<!-- f' +
      'oo--'#239#191#189'"'#10'|   <body>'),
    (Name: 'domjs-unsafe 9'; Container: '';
      Input: '<script type="data"><!-- foo-';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       type="data"'#10'|       "<!-- f' +
      'oo-"'#10'|   <body>'),
    (Name: 'domjs-unsafe 10'; Container: '';
      Input: '<script type="data"><!-- foo-<</script>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       type="data"'#10'|       "<!-- f' +
      'oo-<"'#10'|   <body>'),
    (Name: 'domjs-unsafe 11'; Container: '';
      Input: '<script type="data"><!-- foo-<S';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       type="data"'#10'|       "<!-- f' +
      'oo-<S"'#10'|   <body>'),
    (Name: 'domjs-unsafe 12'; Container: '';
      Input: '<script type="data"><!-- foo-</SCRIPT>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       type="data"'#10'|       "<!-- f' +
      'oo-"'#10'|   <body>'),
    (Name: 'domjs-unsafe 13'; Container: '';
      Input: '<script type="data"><!--<p></script>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       type="data"'#10'|       "<!--<p' +
      '>"'#10'|   <body>'),
    (Name: 'domjs-unsafe 14'; Container: '';
      Input: '<script type="data"><!--<script></script></script>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       type="data"'#10'|       "<!--<s' +
      'cript></script>"'#10'|   <body>'),
    (Name: 'domjs-unsafe 15'; Container: '';
      Input: '<script type="data"><!--<script>'#0'</script></script>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       type="data"'#10'|       "<!--<s' +
      'cript>'#239#191#189'</script>"'#10'|   <body>'),
    (Name: 'domjs-unsafe 16'; Container: '';
      Input: '<script type="data"><!--<script>-'#0'</script></script>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       type="data"'#10'|       "<!--<s' +
      'cript>-'#239#191#189'</script>"'#10'|   <body>'),
    (Name: 'domjs-unsafe 17'; Container: '';
      Input: '<script type="data"><!--<script>--'#0'</script></script>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       type="data"'#10'|       "<!--<s' +
      'cript>--'#239#191#189'</script>"'#10'|   <body>'),
    (Name: 'domjs-unsafe 18'; Container: '';
      Input: '<script type="data"><!--<script>---</script></script>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       type="data"'#10'|       "<!--<s' +
      'cript>---</script>"'#10'|   <body>'),
    (Name: 'domjs-unsafe 19'; Container: '';
      Input: '<script type="data"><!--<script></scrip></SCRIPT></script>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       type="data"'#10'|       "<!--<s' +
      'cript></scrip></SCRIPT>"'#10'|   <body>'),
    (Name: 'domjs-unsafe 20'; Container: '';
      Input: '<script type="data"><!--<script></scrip </SCRIPT></script>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       type="data"'#10'|       "<!--<s' +
      'cript></scrip </SCRIPT>"'#10'|   <body>'),
    (Name: 'domjs-unsafe 21'; Container: '';
      Input: '<script type="data"><!--<script></scrip/</SCRIPT></script>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       type="data"'#10'|       "<!--<s' +
      'cript></scrip/</SCRIPT>"'#10'|   <body>'),
    (Name: 'domjs-unsafe 22'; Container: '';
      Input: '<script type="data"></scrip/></script>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       type="data"'#10'|       "</scri' +
      'p/>"'#10'|   <body>'),
    (Name: 'domjs-unsafe 23'; Container: '';
      Input: '<script type="data"></scrip ></script>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       type="data"'#10'|       "</scri' +
      'p >"'#10'|   <body>'),
    (Name: 'domjs-unsafe 24'; Container: '';
      Input: '<script type="data"><!--</scrip></script>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       type="data"'#10'|       "<!--</' +
      'scrip>"'#10'|   <body>'),
    (Name: 'domjs-unsafe 25'; Container: '';
      Input: '<script type="data"><!--</scrip </script>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       type="data"'#10'|       "<!--</' +
      'scrip "'#10'|   <body>'),
    (Name: 'domjs-unsafe 26'; Container: '';
      Input: '<script type="data"><!--</scrip/</script>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       type="data"'#10'|       "<!--</' +
      'scrip/"'#10'|   <body>'),
    (Name: 'domjs-unsafe 27'; Container: '';
      Input: '<!DOCTYPE html><!DOCTYPE html>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'domjs-unsafe 28'; Container: '';
      Input: '<html><!DOCTYPE html>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'domjs-unsafe 29'; Container: '';
      Input: '<html><head><!DOCTYPE html></head>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'domjs-unsafe 30'; Container: '';
      Input: '<html><head></head><!DOCTYPE html>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'domjs-unsafe 31'; Container: '';
      Input: '<body></body><!DOCTYPE html>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'domjs-unsafe 32'; Container: '';
      Input: '<table><!DOCTYPE html></table>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'),
    (Name: 'domjs-unsafe 33'; Container: '';
      Input: '<select><!DOCTYPE html></select>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'),
    (Name: 'domjs-unsafe 34'; Container: '';
      Input: '<table><colgroup><!DOCTYPE html></colgroup></table>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <colgroup>'),
    (Name: 'domjs-unsafe 35'; Container: '';
      Input: '<table><colgroup><!--test--></colgroup></table>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <colgroup>'#10'| ' +
      '        <!-- test -->'),
    (Name: 'domjs-unsafe 36'; Container: '';
      Input: '<table><colgroup><html></colgroup></table>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <colgroup>'),
    (Name: 'domjs-unsafe 37'; Container: '';
      Input: '<table><colgroup> foo</colgroup></table>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "foo"'#10'|     <table>'#10'|       <' +
      'colgroup>'#10'|         " "'),
    (Name: 'domjs-unsafe 38'; Container: '';
      Input: '<select><!--test--></select>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'#10'|       <!-- test -->'),
    (Name: 'domjs-unsafe 39'; Container: '';
      Input: '<select><html></select>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'),
    (Name: 'domjs-unsafe 40'; Container: '';
      Input: '<frameset><html></frameset>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <frameset>'),
    (Name: 'domjs-unsafe 41'; Container: '';
      Input: '<frameset></frameset><html>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <frameset>'),
    (Name: 'domjs-unsafe 42'; Container: '';
      Input: '<frameset></frameset><!DOCTYPE html>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <frameset>'),
    (Name: 'domjs-unsafe 43'; Container: '';
      Input: '<html><body></body></html><!DOCTYPE html>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'domjs-unsafe 44'; Container: '';
      Input: '<svg><!DOCTYPE html></svg>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'),
    (Name: 'domjs-unsafe 45'; Container: '';
      Input: '<svg><font></font></svg>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|       <svg font>'),
    (Name: 'domjs-unsafe 46'; Container: '';
      Input: '<svg><font id=foo></font></svg>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|       <svg font>'#10'|' +
      '         id="foo"'),
    (Name: 'domjs-unsafe 47'; Container: '';
      Input: '<svg><font size=4></font></svg>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|     <font>'#10'|     ' +
      '  size="4"'),
    (Name: 'domjs-unsafe 48'; Container: '';
      Input: '<svg><font color=red></font></svg>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|     <font>'#10'|     ' +
      '  color="red"'),
    (Name: 'domjs-unsafe 49'; Container: '';
      Input: '<svg><font font=sans></font></svg>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|       <svg font>'#10'|' +
      '         font="sans"'),
    (Name: 'entities01 1'; Container: '';
      Input: 'FOO&gt;BAR';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO>BAR"'),
    (Name: 'entities01 2'; Container: '';
      Input: 'FOO&gtBAR';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO>BAR"'),
    (Name: 'entities01 3'; Container: '';
      Input: 'FOO&gt BAR';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO> BAR"'),
    (Name: 'entities01 4'; Container: '';
      Input: 'FOO&gt;;;BAR';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO>;;BAR"'),
    (Name: 'entities01 5'; Container: '';
      Input: 'I''m &notit; I tell you';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "I''m '#194#172'it; I tell you"'),
    (Name: 'entities01 6'; Container: '';
      Input: 'I''m &notin; I tell you';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "I''m '#226#136#137' I tell you"'),
    (Name: 'entities01 7'; Container: '';
      Input: '&ammmp;';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "&ammmp;"'),
    (Name: 'entities01 8'; Container: '';
      Input: '&ammmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmm' +
      'mmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmm' +
      'mmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmm' +
      'mmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmm' +
      'mmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmm' +
      'mmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmm' +
      'mmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmm' +
      'mmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmm' +
      'mmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmm' +
      'mmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmp;';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "&ammmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmm' +
      'mmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmm' +
      'mmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmm' +
      'mmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmm' +
      'mmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmm' +
      'mmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmm' +
      'mmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmm' +
      'mmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmm' +
      'mmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmm' +
      'mmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmm' +
      'mmmmmmmmmmmmp;"'),
    (Name: 'entities01 9'; Container: '';
      Input: 'FOO& BAR';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO& BAR"'),
    (Name: 'entities01 10'; Container: '';
      Input: 'FOO&<BAR>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO&"'#10'|     <bar>'),
    (Name: 'entities01 11'; Container: '';
      Input: 'FOO&&&&gt;BAR';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO&&&>BAR"'),
    (Name: 'entities01 12'; Container: '';
      Input: 'FOO&#41;BAR';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO)BAR"'),
    (Name: 'entities01 13'; Container: '';
      Input: 'FOO&#x41;BAR';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOOABAR"'),
    (Name: 'entities01 14'; Container: '';
      Input: 'FOO&#X41;BAR';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOOABAR"'),
    (Name: 'entities01 15'; Container: '';
      Input: 'FOO&#BAR';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO&#BAR"'),
    (Name: 'entities01 16'; Container: '';
      Input: 'FOO&#ZOO';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO&#ZOO"'),
    (Name: 'entities01 17'; Container: '';
      Input: 'FOO&#xBAR';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO'#194#186'R"'),
    (Name: 'entities01 18'; Container: '';
      Input: 'FOO&#xZOO';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO&#xZOO"'),
    (Name: 'entities01 19'; Container: '';
      Input: 'FOO&#XZOO';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO&#XZOO"'),
    (Name: 'entities01 20'; Container: '';
      Input: 'FOO&#41BAR';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO)BAR"'),
    (Name: 'entities01 21'; Container: '';
      Input: 'FOO&#x41BAR';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO'#228#134#186'R"'),
    (Name: 'entities01 22'; Container: '';
      Input: 'FOO&#x41ZOO';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOOAZOO"'),
    (Name: 'entities01 23'; Container: '';
      Input: 'FOO&#x0000;ZOO';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO'#239#191#189'ZOO"'),
    (Name: 'entities01 24'; Container: '';
      Input: 'FOO&#x0078;ZOO';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOOxZOO"'),
    (Name: 'entities01 25'; Container: '';
      Input: 'FOO&#x0079;ZOO';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOOyZOO"'),
    (Name: 'entities01 26'; Container: '';
      Input: 'FOO&#x0080;ZOO';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO'#226#130#172'ZOO"'),
    (Name: 'entities01 27'; Container: '';
      Input: 'FOO&#x0081;ZOO';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO'#194#129'ZOO"'),
    (Name: 'entities01 28'; Container: '';
      Input: 'FOO&#x0082;ZOO';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO'#226#128#154'ZOO"'),
    (Name: 'entities01 29'; Container: '';
      Input: 'FOO&#x0083;ZOO';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO'#198#146'ZOO"'),
    (Name: 'entities01 30'; Container: '';
      Input: 'FOO&#x0084;ZOO';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO'#226#128#158'ZOO"'),
    (Name: 'entities01 31'; Container: '';
      Input: 'FOO&#x0085;ZOO';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO'#226#128#166'ZOO"'),
    (Name: 'entities01 32'; Container: '';
      Input: 'FOO&#x0086;ZOO';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO'#226#128#160'ZOO"'),
    (Name: 'entities01 33'; Container: '';
      Input: 'FOO&#x0087;ZOO';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO'#226#128#161'ZOO"'),
    (Name: 'entities01 34'; Container: '';
      Input: 'FOO&#x0088;ZOO';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO'#203#134'ZOO"'),
    (Name: 'entities01 35'; Container: '';
      Input: 'FOO&#x0089;ZOO';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO'#226#128#176'ZOO"'),
    (Name: 'entities01 36'; Container: '';
      Input: 'FOO&#x008A;ZOO';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO'#197#160'ZOO"'),
    (Name: 'entities01 37'; Container: '';
      Input: 'FOO&#x008B;ZOO';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO'#226#128#185'ZOO"'),
    (Name: 'entities01 38'; Container: '';
      Input: 'FOO&#x008C;ZOO';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO'#197#146'ZOO"'),
    (Name: 'entities01 39'; Container: '';
      Input: 'FOO&#x008D;ZOO';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO'#194#141'ZOO"'),
    (Name: 'entities01 40'; Container: '';
      Input: 'FOO&#x008E;ZOO';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO'#197#189'ZOO"'),
    (Name: 'entities01 41'; Container: '';
      Input: 'FOO&#x008F;ZOO';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO'#194#143'ZOO"'),
    (Name: 'entities01 42'; Container: '';
      Input: 'FOO&#x0090;ZOO';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO'#194#144'ZOO"'),
    (Name: 'entities01 43'; Container: '';
      Input: 'FOO&#x0091;ZOO';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO'#226#128#152'ZOO"'),
    (Name: 'entities01 44'; Container: '';
      Input: 'FOO&#x0092;ZOO';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO'#226#128#153'ZOO"'),
    (Name: 'entities01 45'; Container: '';
      Input: 'FOO&#x0093;ZOO';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO'#226#128#156'ZOO"'),
    (Name: 'entities01 46'; Container: '';
      Input: 'FOO&#x0094;ZOO';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO'#226#128#157'ZOO"'),
    (Name: 'entities01 47'; Container: '';
      Input: 'FOO&#x0095;ZOO';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO'#226#128#162'ZOO"'),
    (Name: 'entities01 48'; Container: '';
      Input: 'FOO&#x0096;ZOO';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO'#226#128#147'ZOO"'),
    (Name: 'entities01 49'; Container: '';
      Input: 'FOO&#x0097;ZOO';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO'#226#128#148'ZOO"'),
    (Name: 'entities01 50'; Container: '';
      Input: 'FOO&#x0098;ZOO';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO'#203#156'ZOO"'),
    (Name: 'entities01 51'; Container: '';
      Input: 'FOO&#x0099;ZOO';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO'#226#132#162'ZOO"'),
    (Name: 'entities01 52'; Container: '';
      Input: 'FOO&#x009A;ZOO';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO'#197#161'ZOO"'),
    (Name: 'entities01 53'; Container: '';
      Input: 'FOO&#x009B;ZOO';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO'#226#128#186'ZOO"'),
    (Name: 'entities01 54'; Container: '';
      Input: 'FOO&#x009C;ZOO';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO'#197#147'ZOO"'),
    (Name: 'entities01 55'; Container: '';
      Input: 'FOO&#x009D;ZOO';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO'#194#157'ZOO"'),
    (Name: 'entities01 56'; Container: '';
      Input: 'FOO&#x009E;ZOO';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO'#197#190'ZOO"'),
    (Name: 'entities01 57'; Container: '';
      Input: 'FOO&#x009F;ZOO';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO'#197#184'ZOO"'),
    (Name: 'entities01 58'; Container: '';
      Input: 'FOO&#x00A0;ZOO';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO'#194#160'ZOO"'),
    (Name: 'entities01 59'; Container: '';
      Input: 'FOO&#xD7FF;ZOO';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO'#237#159#191'ZOO"'),
    (Name: 'entities01 60'; Container: '';
      Input: 'FOO&#xD800;ZOO';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO'#239#191#189'ZOO"'),
    (Name: 'entities01 61'; Container: '';
      Input: 'FOO&#xD801;ZOO';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO'#239#191#189'ZOO"'),
    (Name: 'entities01 62'; Container: '';
      Input: 'FOO&#xDFFE;ZOO';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO'#239#191#189'ZOO"'),
    (Name: 'entities01 63'; Container: '';
      Input: 'FOO&#xDFFF;ZOO';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO'#239#191#189'ZOO"'),
    (Name: 'entities01 64'; Container: '';
      Input: 'FOO&#xE000;ZOO';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO'#238#128#128'ZOO"'),
    (Name: 'entities01 65'; Container: '';
      Input: 'FOO&#x10FFFE;ZOO';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO'#244#143#191#190'ZOO"'),
    (Name: 'entities01 66'; Container: '';
      Input: 'FOO&#x1087D4;ZOO';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO'#244#136#159#148'ZOO"'),
    (Name: 'entities01 67'; Container: '';
      Input: 'FOO&#x10FFFF;ZOO';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO'#244#143#191#191'ZOO"'),
    (Name: 'entities01 68'; Container: '';
      Input: 'FOO&#x110000;ZOO';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO'#239#191#189'ZOO"'),
    (Name: 'entities01 69'; Container: '';
      Input: 'FOO&#xFFFFFF;ZOO';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO'#239#191#189'ZOO"'),
    (Name: 'entities01 70'; Container: '';
      Input: 'FOO&#11111111111';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO'#239#191#189'"'),
    (Name: 'entities01 71'; Container: '';
      Input: 'FOO&#1111111111';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO'#239#191#189'"'),
    (Name: 'entities01 72'; Container: '';
      Input: 'FOO&#111111111111';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO'#239#191#189'"'),
    (Name: 'entities01 73'; Container: '';
      Input: 'FOO&#11111111111ZOO';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO'#239#191#189'ZOO"'),
    (Name: 'entities01 74'; Container: '';
      Input: 'FOO&#1111111111ZOO';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO'#239#191#189'ZOO"'),
    (Name: 'entities01 75'; Container: '';
      Input: 'FOO&#111111111111ZOO';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO'#239#191#189'ZOO"'),
    (Name: 'entities02 1'; Container: '';
      Input: '<div bar="ZZ&gt;YY"></div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       bar="ZZ>YY"'),
    (Name: 'entities02 2'; Container: '';
      Input: '<div bar="ZZ&"></div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       bar="ZZ&"'),
    (Name: 'entities02 3'; Container: '';
      Input: '<div bar=''ZZ&''></div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       bar="ZZ&"'),
    (Name: 'entities02 4'; Container: '';
      Input: '<div bar=ZZ&></div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       bar="ZZ&"'),
    (Name: 'entities02 5'; Container: '';
      Input: '<div bar="ZZ&gt=YY"></div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       bar="ZZ&gt=YY"'),
    (Name: 'entities02 6'; Container: '';
      Input: '<div bar="ZZ&gt0YY"></div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       bar="ZZ&gt0YY"'),
    (Name: 'entities02 7'; Container: '';
      Input: '<div bar="ZZ&gt9YY"></div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       bar="ZZ&gt9YY"'),
    (Name: 'entities02 8'; Container: '';
      Input: '<div bar="ZZ&gtaYY"></div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       bar="ZZ&gtaYY"'),
    (Name: 'entities02 9'; Container: '';
      Input: '<div bar="ZZ&gtZYY"></div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       bar="ZZ&gtZYY"'),
    (Name: 'entities02 10'; Container: '';
      Input: '<div bar="ZZ&gt YY"></div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       bar="ZZ> YY"'),
    (Name: 'entities02 11'; Container: '';
      Input: '<div bar="ZZ&gt"></div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       bar="ZZ>"'),
    (Name: 'entities02 12'; Container: '';
      Input: '<div bar=''ZZ&gt''></div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       bar="ZZ>"'),
    (Name: 'entities02 13'; Container: '';
      Input: '<div bar=ZZ&gt></div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       bar="ZZ>"'),
    (Name: 'entities02 14'; Container: '';
      Input: '<div bar="ZZ&pound_id=23"></div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       bar="ZZ'#194#163'_i' +
      'd=23"'),
    (Name: 'entities02 15'; Container: '';
      Input: '<div bar="ZZ&prod_id=23"></div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       bar="ZZ&prod_id=23"'),
    (Name: 'entities02 16'; Container: '';
      Input: '<div bar="ZZ&pound;_id=23"></div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       bar="ZZ'#194#163'_i' +
      'd=23"'),
    (Name: 'entities02 17'; Container: '';
      Input: '<div bar="ZZ&prod;_id=23"></div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       bar="ZZ'#226#136#143 +
      '_id=23"'),
    (Name: 'entities02 18'; Container: '';
      Input: '<div bar="ZZ&pound=23"></div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       bar="ZZ&pound=23"'),
    (Name: 'entities02 19'; Container: '';
      Input: '<div bar="ZZ&prod=23"></div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       bar="ZZ&prod=23"'),
    (Name: 'entities02 20'; Container: '';
      Input: '<div>ZZ&pound_id=23</div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       "ZZ'#194#163'_id=23' +
      '"'),
    (Name: 'entities02 21'; Container: '';
      Input: '<div>ZZ&prod_id=23</div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       "ZZ&prod_id=23"'),
    (Name: 'entities02 22'; Container: '';
      Input: '<div>ZZ&pound;_id=23</div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       "ZZ'#194#163'_id=23' +
      '"'),
    (Name: 'entities02 23'; Container: '';
      Input: '<div>ZZ&prod;_id=23</div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       "ZZ'#226#136#143'_i' +
      'd=23"'),
    (Name: 'entities02 24'; Container: '';
      Input: '<div>ZZ&pound=23</div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       "ZZ'#194#163'=23"'),
    (Name: 'entities02 25'; Container: '';
      Input: '<div>ZZ&prod=23</div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       "ZZ&prod=23"'),
    (Name: 'entities02 26'; Container: '';
      Input: '<div>ZZ&AElig=</div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       "ZZ'#195#134'="'),
    (Name: 'html5test-com 1'; Container: '';
      Input: '<div<div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div<div>'),
    (Name: 'html5test-com 2'; Container: '';
      Input: '<div foo<bar=''''>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       foo<bar=""'),
    (Name: 'html5test-com 3'; Container: '';
      Input: '<div foo=`bar`>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       foo="`bar`"'),
    (Name: 'html5test-com 4'; Container: '';
      Input: '<div \"foo=''''>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       \"foo=""'),
    (Name: 'html5test-com 5'; Container: '';
      Input: '<a href=''\nbar''></a>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <a>'#10'|       href="\nbar"'),
    (Name: 'html5test-com 6'; Container: '';
      Input: '<!DOCTYPE html>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'html5test-com 7'; Container: '';
      Input: '&lang;&rang;';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "'#226#159#168#226#159#169'"'),
    (Name: 'html5test-com 8'; Container: '';
      Input: '&apos;';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "''"'),
    (Name: 'html5test-com 9'; Container: '';
      Input: '&ImaginaryI;';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "'#226#133#136'"'),
    (Name: 'html5test-com 10'; Container: '';
      Input: '&Kopf;';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "'#240#157#149#130'"'),
    (Name: 'html5test-com 11'; Container: '';
      Input: '&notinva;';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "'#226#136#137'"'),
    (Name: 'html5test-com 12'; Container: '';
      Input: '<?import namespace="foo" implementation="#bar">';
      Tree: '#document'#10'| <!-- ?import namespace="foo" implementation="#bar" -->'#10'| <html>'#10'|   <head>'#10 +
      '|   <body>'),
    (Name: 'html5test-com 13'; Container: '';
      Input: '<!--foo--bar-->';
      Tree: '#document'#10'| <!-- foo--bar -->'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'html5test-com 14'; Container: '';
      Input: '<![CDATA[x]]>';
      Tree: '#document'#10'| <!-- [CDATA[x]] -->'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'html5test-com 15'; Container: '';
      Input: '<textarea><!--</textarea>--></textarea>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <textarea>'#10'|       "<!--"'#10'|  ' +
      '   "-->"'),
    (Name: 'html5test-com 16'; Container: '';
      Input: '<textarea><!--</textarea>-->';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <textarea>'#10'|       "<!--"'#10'|  ' +
      '   "-->"'),
    (Name: 'html5test-com 17'; Container: '';
      Input: '<style><!--</style>--></style>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <style>'#10'|       "<!--"'#10'|   <body>'#10'|     ' +
      '"-->"'),
    (Name: 'html5test-com 18'; Container: '';
      Input: '<style><!--</style>-->';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <style>'#10'|       "<!--"'#10'|   <body>'#10'|     ' +
      '"-->"'),
    (Name: 'html5test-com 19'; Container: '';
      Input: '<ul><li>A </li> <li>B</li></ul>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <ul>'#10'|       <li>'#10'|         "' +
      'A "'#10'|       " "'#10'|       <li>'#10'|         "B"'),
    (Name: 'html5test-com 20'; Container: '';
      Input: '<table><form><input type=hidden><input></form><div></div></table>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <input>'#10'|     <div>'#10'|     <ta' +
      'ble>'#10'|       <form>'#10'|       <input>'#10'|         type="hidden"'),
    (Name: 'html5test-com 21'; Container: '';
      Input: '<i>A<b>B<p></i>C</b>D';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <i>'#10'|       "A"'#10'|       <b>'#10 +
      '|         "B"'#10'|     <b>'#10'|     <p>'#10'|       <b>'#10'|         <i>'#10'|         "C"'#10'| ' +
      '      "D"'),
    (Name: 'html5test-com 22'; Container: '';
      Input: '<div></div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'),
    (Name: 'html5test-com 23'; Container: '';
      Input: '<svg></svg>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'),
    (Name: 'html5test-com 24'; Container: '';
      Input: '<math></math>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'),
    (Name: 'inbody01 1'; Container: '';
      Input: '<button>1</foo>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <button>'#10'|       "1"'),
    (Name: 'inbody01 2'; Container: '';
      Input: '<foo>1<p>2</foo>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <foo>'#10'|       "1"'#10'|       <p>' +
      #10'|         "2"'),
    (Name: 'inbody01 3'; Container: '';
      Input: '<dd>1</foo>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <dd>'#10'|       "1"'),
    (Name: 'inbody01 4'; Container: '';
      Input: '<foo>1<dd>2</foo>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <foo>'#10'|       "1"'#10'|       <dd' +
      '>'#10'|         "2"'),
    (Name: 'innerHTML_adoption01 1'; Container: 'div';
      Input: '<b><em><foo><foob><fooc><aside></b></em>';
      Tree: '#document'#10'| <b>'#10'|   <em>'#10'|     <foo>'#10'|       <foob>'#10'|         <fooc>'#10'| <asid' +
      'e>'#10'|   <b>'),
    (Name: 'innerHTML_foreign-fragment 1'; Container: 'svg path';
      Input: '<nobr>X';
      Tree: '#document'#10'| <nobr>'#10'|   "X"'),
    (Name: 'innerHTML_foreign-fragment 2'; Container: 'svg path';
      Input: '<font color></font>X';
      Tree: '#document'#10'| <font>'#10'|   color=""'#10'| "X"'),
    (Name: 'innerHTML_foreign-fragment 3'; Container: 'svg path';
      Input: '<font></font>X';
      Tree: '#document'#10'| <svg font>'#10'| "X"'),
    (Name: 'innerHTML_foreign-fragment 4'; Container: 'svg path';
      Input: '<g></path>X';
      Tree: '#document'#10'| <svg g>'#10'|   "X"'),
    (Name: 'innerHTML_foreign-fragment 5'; Container: 'svg path';
      Input: '</path>X';
      Tree: '#document'#10'| "X"'),
    (Name: 'innerHTML_foreign-fragment 6'; Container: 'svg foreignObject';
      Input: '</foreignObject>X';
      Tree: '#document'#10'| "X"'),
    (Name: 'innerHTML_foreign-fragment 7'; Container: 'svg desc';
      Input: '</desc>X';
      Tree: '#document'#10'| "X"'),
    (Name: 'innerHTML_foreign-fragment 8'; Container: 'svg title';
      Input: '</title>X';
      Tree: '#document'#10'| "X"'),
    (Name: 'innerHTML_foreign-fragment 9'; Container: 'svg svg';
      Input: '</svg>X';
      Tree: '#document'#10'| "X"'),
    (Name: 'innerHTML_foreign-fragment 10'; Container: 'math mfenced';
      Input: '</mfenced>X';
      Tree: '#document'#10'| "X"'),
    (Name: 'innerHTML_foreign-fragment 11'; Container: 'math malignmark';
      Input: '</malignmark>X';
      Tree: '#document'#10'| "X"'),
    (Name: 'innerHTML_foreign-fragment 12'; Container: 'math math';
      Input: '</math>X';
      Tree: '#document'#10'| "X"'),
    (Name: 'innerHTML_foreign-fragment 13'; Container: 'math annotation-xml';
      Input: '</annotation-xml>X';
      Tree: '#document'#10'| "X"'),
    (Name: 'innerHTML_foreign-fragment 14'; Container: 'math mtext';
      Input: '</mtext>X';
      Tree: '#document'#10'| "X"'),
    (Name: 'innerHTML_foreign-fragment 15'; Container: 'math mi';
      Input: '</mi>X';
      Tree: '#document'#10'| "X"'),
    (Name: 'innerHTML_foreign-fragment 16'; Container: 'math mo';
      Input: '</mo>X';
      Tree: '#document'#10'| "X"'),
    (Name: 'innerHTML_foreign-fragment 17'; Container: 'math mn';
      Input: '</mn>X';
      Tree: '#document'#10'| "X"'),
    (Name: 'innerHTML_foreign-fragment 18'; Container: 'math ms';
      Input: '</ms>X';
      Tree: '#document'#10'| "X"'),
    (Name: 'innerHTML_foreign-fragment 19'; Container: 'math ms';
      Input: '<b></b><mglyph/><i></i><malignmark/><u></u><ms/>X';
      Tree: '#document'#10'| <b>'#10'| <math mglyph>'#10'| <i>'#10'| <math malignmark>'#10'| <u>'#10'| <ms>'#10'|' +
      '   "X"'),
    (Name: 'innerHTML_foreign-fragment 20'; Container: 'math ms';
      Input: '<malignmark></malignmark>';
      Tree: '#document'#10'| <math malignmark>'),
    (Name: 'innerHTML_foreign-fragment 21'; Container: 'math ms';
      Input: '<div></div>';
      Tree: '#document'#10'| <div>'),
    (Name: 'innerHTML_foreign-fragment 22'; Container: 'math ms';
      Input: '<figure></figure>';
      Tree: '#document'#10'| <figure>'),
    (Name: 'innerHTML_foreign-fragment 23'; Container: 'math mn';
      Input: '<b></b><mglyph/><i></i><malignmark/><u></u><mn/>X';
      Tree: '#document'#10'| <b>'#10'| <math mglyph>'#10'| <i>'#10'| <math malignmark>'#10'| <u>'#10'| <mn>'#10'|' +
      '   "X"'),
    (Name: 'innerHTML_foreign-fragment 24'; Container: 'math mn';
      Input: '<malignmark></malignmark>';
      Tree: '#document'#10'| <math malignmark>'),
    (Name: 'innerHTML_foreign-fragment 25'; Container: 'math mn';
      Input: '<div></div>';
      Tree: '#document'#10'| <div>'),
    (Name: 'innerHTML_foreign-fragment 26'; Container: 'math mn';
      Input: '<figure></figure>';
      Tree: '#document'#10'| <figure>'),
    (Name: 'innerHTML_foreign-fragment 27'; Container: 'math mo';
      Input: '<b></b><mglyph/><i></i><malignmark/><u></u><mo/>X';
      Tree: '#document'#10'| <b>'#10'| <math mglyph>'#10'| <i>'#10'| <math malignmark>'#10'| <u>'#10'| <mo>'#10'|' +
      '   "X"'),
    (Name: 'innerHTML_foreign-fragment 28'; Container: 'math mo';
      Input: '<malignmark></malignmark>';
      Tree: '#document'#10'| <math malignmark>'),
    (Name: 'innerHTML_foreign-fragment 29'; Container: 'math mo';
      Input: '<div></div>';
      Tree: '#document'#10'| <div>'),
    (Name: 'innerHTML_foreign-fragment 30'; Container: 'math mo';
      Input: '<figure></figure>';
      Tree: '#document'#10'| <figure>'),
    (Name: 'innerHTML_foreign-fragment 31'; Container: 'math mi';
      Input: '<b></b><mglyph/><i></i><malignmark/><u></u><mi/>X';
      Tree: '#document'#10'| <b>'#10'| <math mglyph>'#10'| <i>'#10'| <math malignmark>'#10'| <u>'#10'| <mi>'#10'|' +
      '   "X"'),
    (Name: 'innerHTML_foreign-fragment 32'; Container: 'math mi';
      Input: '<malignmark></malignmark>';
      Tree: '#document'#10'| <math malignmark>'),
    (Name: 'innerHTML_foreign-fragment 33'; Container: 'math mi';
      Input: '<div></div>';
      Tree: '#document'#10'| <div>'),
    (Name: 'innerHTML_foreign-fragment 34'; Container: 'math mi';
      Input: '<figure></figure>';
      Tree: '#document'#10'| <figure>'),
    (Name: 'innerHTML_foreign-fragment 35'; Container: 'math mtext';
      Input: '<b></b><mglyph/><i></i><malignmark/><u></u><mtext/>X';
      Tree: '#document'#10'| <b>'#10'| <math mglyph>'#10'| <i>'#10'| <math malignmark>'#10'| <u>'#10'| <mtext>'#10 +
      '|   "X"'),
    (Name: 'innerHTML_foreign-fragment 36'; Container: 'math mtext';
      Input: '<malignmark></malignmark>';
      Tree: '#document'#10'| <math malignmark>'),
    (Name: 'innerHTML_foreign-fragment 37'; Container: 'math mtext';
      Input: '<div></div>';
      Tree: '#document'#10'| <div>'),
    (Name: 'innerHTML_foreign-fragment 38'; Container: 'math mtext';
      Input: '<figure></figure>';
      Tree: '#document'#10'| <figure>'),
    (Name: 'innerHTML_foreign-fragment 39'; Container: 'math annotation-xml';
      Input: '<div></div>';
      Tree: '#document'#10'| <div>'),
    (Name: 'innerHTML_foreign-fragment 40'; Container: 'math annotation-xml';
      Input: '<figure></figure>';
      Tree: '#document'#10'| <math figure>'),
    (Name: 'innerHTML_foreign-fragment 41'; Container: 'math math';
      Input: '<div></div>';
      Tree: '#document'#10'| <div>'),
    (Name: 'innerHTML_foreign-fragment 42'; Container: 'math math';
      Input: '<figure></figure>';
      Tree: '#document'#10'| <math figure>'),
    (Name: 'innerHTML_foreign-fragment 43'; Container: 'svg foreignObject';
      Input: '<div></div>';
      Tree: '#document'#10'| <div>'),
    (Name: 'innerHTML_foreign-fragment 44'; Container: 'svg foreignObject';
      Input: '<figure></figure>';
      Tree: '#document'#10'| <figure>'),
    (Name: 'innerHTML_foreign-fragment 45'; Container: 'svg title';
      Input: '<div></div>';
      Tree: '#document'#10'| <div>'),
    (Name: 'innerHTML_foreign-fragment 46'; Container: 'svg title';
      Input: '<figure></figure>';
      Tree: '#document'#10'| <figure>'),
    (Name: 'innerHTML_foreign-fragment 47'; Container: 'svg desc';
      Input: '<figure></figure>';
      Tree: '#document'#10'| <figure>'),
    (Name: 'innerHTML_foreign-fragment 48'; Container: 'svg svg';
      Input: '<div><h1>X</h1></div>';
      Tree: '#document'#10'| <div>'#10'|   <h1>'#10'|     "X"'),
    (Name: 'innerHTML_foreign-fragment 49'; Container: 'svg svg';
      Input: '<div></div>';
      Tree: '#document'#10'| <div>'),
    (Name: 'innerHTML_foreign-fragment 50'; Container: 'svg desc';
      Input: '<div></div>';
      Tree: '#document'#10'| <div>'),
    (Name: 'innerHTML_foreign-fragment 51'; Container: 'svg desc';
      Input: '<plaintext><foo>';
      Tree: '#document'#10'| <plaintext>'#10'|   "<foo>"'),
    (Name: 'innerHTML_foreign-fragment 52'; Container: 'svg desc';
      Input: '<frameset>X';
      Tree: '#document'#10'| "X"'),
    (Name: 'innerHTML_foreign-fragment 53'; Container: 'svg desc';
      Input: '<head>X';
      Tree: '#document'#10'| "X"'),
    (Name: 'innerHTML_foreign-fragment 54'; Container: 'svg desc';
      Input: '<body>X';
      Tree: '#document'#10'| "X"'),
    (Name: 'innerHTML_foreign-fragment 55'; Container: 'svg desc';
      Input: '<html>X';
      Tree: '#document'#10'| "X"'),
    (Name: 'innerHTML_foreign-fragment 56'; Container: 'svg desc';
      Input: '<html class="foo">X';
      Tree: '#document'#10'| "X"'),
    (Name: 'innerHTML_foreign-fragment 57'; Container: 'svg desc';
      Input: '<body class="foo">X';
      Tree: '#document'#10'| "X"'),
    (Name: 'innerHTML_foreign-fragment 58'; Container: 'div';
      Input: '<svg><p>';
      Tree: '#document'#10'| <svg svg>'#10'| <p>'),
    (Name: 'innerHTML_foreign-fragment 59'; Container: 'svg svg';
      Input: '<p>';
      Tree: '#document'#10'| <p>'),
    (Name: 'innerHTML_foreign-fragment 60'; Container: 'div';
      Input: '<svg></p><foo>';
      Tree: '#document'#10'| <svg svg>'#10'| <p>'#10'| <foo>'),
    (Name: 'innerHTML_foreign-fragment 61'; Container: 'div';
      Input: '<svg></br><foo>';
      Tree: '#document'#10'| <svg svg>'#10'| <br>'#10'| <foo>'),
    (Name: 'innerHTML_foreign-fragment 62'; Container: 'svg svg';
      Input: '</p><foo>';
      Tree: '#document'#10'| <p>'#10'| <svg foo>'),
    (Name: 'innerHTML_foreign-fragment 63'; Container: 'svg svg';
      Input: '</br><foo>';
      Tree: '#document'#10'| <br>'#10'| <svg foo>'),
    (Name: 'innerHTML_foreign-fragment 64'; Container: 'svg svg';
      Input: '<body><foo>';
      Tree: '#document'#10'| <svg foo>'),
    (Name: 'innerHTML_foreign-fragment 65'; Container: 'svg svg';
      Input: '<p><foo>';
      Tree: '#document'#10'| <p>'#10'|   <foo>'),
    (Name: 'innerHTML_foreign-fragment 66'; Container: 'svg svg';
      Input: '<p></p><foo>';
      Tree: '#document'#10'| <p>'#10'| <svg foo>'),
    (Name: 'innerHTML_math 1'; Container: 'td';
      Input: '<math><tr><td><mo><tr>';
      Tree: '#document'#10'| <math math>'#10'|   <math tr>'#10'|     <math td>'#10'|       <math mo>'),
    (Name: 'innerHTML_math 2'; Container: 'tr';
      Input: '<math><tr><td><mo><tr>';
      Tree: '#document'#10'| <math math>'#10'|   <math tr>'#10'|     <math td>'#10'|       <math mo>'),
    (Name: 'innerHTML_math 3'; Container: 'thead';
      Input: '<math><thead><mo><tbody>';
      Tree: '#document'#10'| <math math>'#10'|   <math thead>'#10'|     <math mo>'),
    (Name: 'innerHTML_math 4'; Container: 'tfoot';
      Input: '<math><tfoot><mo><tbody>';
      Tree: '#document'#10'| <math math>'#10'|   <math tfoot>'#10'|     <math mo>'),
    (Name: 'innerHTML_math 5'; Container: 'tbody';
      Input: '<math><tbody><mo><tfoot>';
      Tree: '#document'#10'| <math math>'#10'|   <math tbody>'#10'|     <math mo>'),
    (Name: 'innerHTML_math 6'; Container: 'tbody';
      Input: '<math><tbody><mo></table>';
      Tree: '#document'#10'| <math math>'#10'|   <math tbody>'#10'|     <math mo>'),
    (Name: 'innerHTML_math 7'; Container: 'tbody';
      Input: '<math><thead><mo></table>';
      Tree: '#document'#10'| <math math>'#10'|   <math thead>'#10'|     <math mo>'),
    (Name: 'innerHTML_math 8'; Container: 'tbody';
      Input: '<math><tfoot><mo></table>';
      Tree: '#document'#10'| <math math>'#10'|   <math tfoot>'#10'|     <math mo>'),
    (Name: 'innerHTML_svg 1'; Container: 'td';
      Input: '<svg><tr><td><title><tr>';
      Tree: '#document'#10'| <svg svg>'#10'|   <svg tr>'#10'|     <svg td>'#10'|       <svg title>'),
    (Name: 'innerHTML_svg 2'; Container: 'tr';
      Input: '<svg><tr><td><title><tr>';
      Tree: '#document'#10'| <svg svg>'#10'|   <svg tr>'#10'|     <svg td>'#10'|       <svg title>'),
    (Name: 'innerHTML_svg 3'; Container: 'thead';
      Input: '<svg><thead><title><tbody>';
      Tree: '#document'#10'| <svg svg>'#10'|   <svg thead>'#10'|     <svg title>'),
    (Name: 'innerHTML_svg 4'; Container: 'tfoot';
      Input: '<svg><tfoot><title><tbody>';
      Tree: '#document'#10'| <svg svg>'#10'|   <svg tfoot>'#10'|     <svg title>'),
    (Name: 'innerHTML_svg 5'; Container: 'tbody';
      Input: '<svg><tbody><title><tfoot>';
      Tree: '#document'#10'| <svg svg>'#10'|   <svg tbody>'#10'|     <svg title>'),
    (Name: 'innerHTML_svg 6'; Container: 'tbody';
      Input: '<svg><tbody><title></table>';
      Tree: '#document'#10'| <svg svg>'#10'|   <svg tbody>'#10'|     <svg title>'),
    (Name: 'innerHTML_svg 7'; Container: 'tbody';
      Input: '<svg><thead><title></table>';
      Tree: '#document'#10'| <svg svg>'#10'|   <svg thead>'#10'|     <svg title>'),
    (Name: 'innerHTML_svg 8'; Container: 'tbody';
      Input: '<svg><tfoot><title></table>';
      Tree: '#document'#10'| <svg svg>'#10'|   <svg tfoot>'#10'|     <svg title>'),
    (Name: 'innerHTML_template 1'; Container: 'template';
      Input: '<template><form><input name="q"></form><div>second</div></template>';
      Tree: '#document'#10'| <template>'#10'|   content'#10'|     <form>'#10'|       <input>'#10'|         name="' +
      'q"'#10'|     <div>'#10'|       "second"'),
    (Name: 'innerHTML_tests4 1'; Container: 'div';
      Input: 'direct div content';
      Tree: '#document'#10'| "direct div content"'),
    (Name: 'innerHTML_tests4 2'; Container: 'textarea';
      Input: 'direct textarea content';
      Tree: '#document'#10'| "direct textarea content"'),
    (Name: 'innerHTML_tests4 3'; Container: 'textarea';
      Input: 'textarea content with <em>pseudo</em> <foo>markup';
      Tree: '#document'#10'| "textarea content with <em>pseudo</em> <foo>markup"'),
    (Name: 'innerHTML_tests4 4'; Container: 'style';
      Input: 'this is &#x0043;DATA inside a <style> element';
      Tree: '#document'#10'| "this is &#x0043;DATA inside a <style> element"'),
    (Name: 'innerHTML_tests4 5'; Container: 'plaintext';
      Input: '</plaintext>';
      Tree: '#document'#10'| "</plaintext>"'),
    (Name: 'innerHTML_tests4 6'; Container: 'html';
      Input: 'setting html''s innerHTML';
      Tree: '#document'#10'| <head>'#10'| <body>'#10'|   "setting html''s innerHTML"'),
    (Name: 'innerHTML_tests4 7'; Container: 'head';
      Input: '<title>setting head''s innerHTML</title>';
      Tree: '#document'#10'| <title>'#10'|   "setting head''s innerHTML"'),
    (Name: 'innerHTML_tests4 8'; Container: 'title';
      Input: 'direct <title> content';
      Tree: '#document'#10'| "direct <title> content"'),
    (Name: 'innerHTML_tests4 9'; Container: 'script';
      Input: '<!-- inside </script> -->';
      Tree: '#document'#10'| "<!-- inside </script> -->"'),
    (Name: 'innerHTML_tests6 1'; Container: 'div';
      Input: '<body>'#10'<div>';
      Tree: '#document'#10'| "'#10'"'#10'| <div>'),
    (Name: 'innerHTML_tests6 2'; Container: 'caption';
      Input: '</caption><div>';
      Tree: '#document'#10'| <div>'),
    (Name: 'innerHTML_tests6 3'; Container: 'caption';
      Input: '</table><div>';
      Tree: '#document'#10'| <div>'),
    (Name: 'innerHTML_tests6 4'; Container: 'td';
      Input: '</table></tbody></tfoot></thead></tr><div>';
      Tree: '#document'#10'| <div>'),
    (Name: 'innerHTML_tests6 5'; Container: 'colgroup';
      Input: 'foo<col>';
      Tree: '#document'#10'| <col>'),
    (Name: 'innerHTML_tests6 6'; Container: 'frameset';
      Input: '</frameset><frame>';
      Tree: '#document'#10'| <frame>'),
    (Name: 'innerHTML_tests6 7'; Container: 'body';
      Input: '</body><div>';
      Tree: '#document'#10'| <div>'),
    (Name: 'innerHTML_tests6 8'; Container: 'tr';
      Input: '</tr><td>';
      Tree: '#document'#10'| <td>'),
    (Name: 'innerHTML_tests6 9'; Container: 'tr';
      Input: '</tbody></tfoot></thead><td>';
      Tree: '#document'#10'| <td>'),
    (Name: 'innerHTML_tests6 10'; Container: 'tbody';
      Input: '<caption><col><colgroup><tbody><tfoot><thead><tr>';
      Tree: '#document'#10'| <tr>'),
    (Name: 'innerHTML_tests6 11'; Container: 'tbody';
      Input: '</table><tr>';
      Tree: '#document'#10'| <tr>'),
    (Name: 'innerHTML_tests6 12'; Container: 'table';
      Input: '</table><tr>';
      Tree: '#document'#10'| <tbody>'#10'|   <tr>'),
    (Name: 'innerHTML_tests6 13'; Container: 'html';
      Input: '<body></body></html>';
      Tree: '#document'#10'| <head>'#10'| <body>'),
    (Name: 'innerHTML_tests7 1'; Container: 'html';
      Input: '<body>X</body></body>';
      Tree: '#document'#10'| <head>'#10'| <body>'#10'|   "X"'),
    (Name: 'innerHTML_tests_innerHTML_1 1'; Container: 'body';
      Input: '<body><span>';
      Tree: '#document'#10'| <span>'),
    (Name: 'innerHTML_tests_innerHTML_1 2'; Container: 'body';
      Input: '<span><body>';
      Tree: '#document'#10'| <span>'),
    (Name: 'innerHTML_tests_innerHTML_1 3'; Container: 'div';
      Input: '<span><body>';
      Tree: '#document'#10'| <span>'),
    (Name: 'innerHTML_tests_innerHTML_1 4'; Container: 'html';
      Input: '<body><span>';
      Tree: '#document'#10'| <head>'#10'| <body>'#10'|   <span>'),
    (Name: 'innerHTML_tests_innerHTML_1 5'; Container: 'body';
      Input: '<frameset><span>';
      Tree: '#document'#10'| <span>'),
    (Name: 'innerHTML_tests_innerHTML_1 6'; Container: 'body';
      Input: '<span><frameset>';
      Tree: '#document'#10'| <span>'),
    (Name: 'innerHTML_tests_innerHTML_1 7'; Container: 'div';
      Input: '<span><frameset>';
      Tree: '#document'#10'| <span>'),
    (Name: 'innerHTML_tests_innerHTML_1 8'; Container: 'html';
      Input: '<frameset><span>';
      Tree: '#document'#10'| <head>'#10'| <frameset>'),
    (Name: 'innerHTML_tests_innerHTML_1 9'; Container: 'table';
      Input: '<table><tr>';
      Tree: '#document'#10'| <tbody>'#10'|   <tr>'),
    (Name: 'innerHTML_tests_innerHTML_1 10'; Container: 'table';
      Input: '</table><tr>';
      Tree: '#document'#10'| <tbody>'#10'|   <tr>'),
    (Name: 'innerHTML_tests_innerHTML_1 11'; Container: 'table';
      Input: '<a>';
      Tree: '#document'#10'| <a>'),
    (Name: 'innerHTML_tests_innerHTML_1 12'; Container: 'table';
      Input: '<a><caption>a';
      Tree: '#document'#10'| <a>'#10'| <caption>'#10'|   "a"'),
    (Name: 'innerHTML_tests_innerHTML_1 13'; Container: 'table';
      Input: '<a><colgroup><col>';
      Tree: '#document'#10'| <a>'#10'| <colgroup>'#10'|   <col>'),
    (Name: 'innerHTML_tests_innerHTML_1 14'; Container: 'table';
      Input: '<a><tbody><tr>';
      Tree: '#document'#10'| <a>'#10'| <tbody>'#10'|   <tr>'),
    (Name: 'innerHTML_tests_innerHTML_1 15'; Container: 'table';
      Input: '<a><tfoot><tr>';
      Tree: '#document'#10'| <a>'#10'| <tfoot>'#10'|   <tr>'),
    (Name: 'innerHTML_tests_innerHTML_1 16'; Container: 'table';
      Input: '<a><thead><tr>';
      Tree: '#document'#10'| <a>'#10'| <thead>'#10'|   <tr>'),
    (Name: 'innerHTML_tests_innerHTML_1 17'; Container: 'table';
      Input: '<a><tr>';
      Tree: '#document'#10'| <a>'#10'| <tbody>'#10'|   <tr>'),
    (Name: 'innerHTML_tests_innerHTML_1 18'; Container: 'table';
      Input: '<a><th>';
      Tree: '#document'#10'| <a>'#10'| <tbody>'#10'|   <tr>'#10'|     <th>'),
    (Name: 'innerHTML_tests_innerHTML_1 19'; Container: 'table';
      Input: '<a><td>';
      Tree: '#document'#10'| <a>'#10'| <tbody>'#10'|   <tr>'#10'|     <td>'),
    (Name: 'innerHTML_tests_innerHTML_1 20'; Container: 'caption';
      Input: '<table></table><tbody>';
      Tree: '#document'#10'| <table>'),
    (Name: 'innerHTML_tests_innerHTML_1 21'; Container: 'caption';
      Input: '</table><span>';
      Tree: '#document'#10'| <span>'),
    (Name: 'innerHTML_tests_innerHTML_1 22'; Container: 'caption';
      Input: '<span></table>';
      Tree: '#document'#10'| <span>'),
    (Name: 'innerHTML_tests_innerHTML_1 23'; Container: 'caption';
      Input: '</caption><span>';
      Tree: '#document'#10'| <span>'),
    (Name: 'innerHTML_tests_innerHTML_1 24'; Container: 'caption';
      Input: '<span></caption><span>';
      Tree: '#document'#10'| <span>'#10'|   <span>'),
    (Name: 'innerHTML_tests_innerHTML_1 25'; Container: 'caption';
      Input: '<span><caption><span>';
      Tree: '#document'#10'| <span>'#10'|   <span>'),
    (Name: 'innerHTML_tests_innerHTML_1 26'; Container: 'caption';
      Input: '<span><col><span>';
      Tree: '#document'#10'| <span>'#10'|   <span>'),
    (Name: 'innerHTML_tests_innerHTML_1 27'; Container: 'caption';
      Input: '<span><colgroup><span>';
      Tree: '#document'#10'| <span>'#10'|   <span>'),
    (Name: 'innerHTML_tests_innerHTML_1 28'; Container: 'caption';
      Input: '<span><html><span>';
      Tree: '#document'#10'| <span>'#10'|   <span>'),
    (Name: 'innerHTML_tests_innerHTML_1 29'; Container: 'caption';
      Input: '<span><tbody><span>';
      Tree: '#document'#10'| <span>'#10'|   <span>'),
    (Name: 'innerHTML_tests_innerHTML_1 30'; Container: 'caption';
      Input: '<span><td><span>';
      Tree: '#document'#10'| <span>'#10'|   <span>'),
    (Name: 'innerHTML_tests_innerHTML_1 31'; Container: 'caption';
      Input: '<span><tfoot><span>';
      Tree: '#document'#10'| <span>'#10'|   <span>'),
    (Name: 'innerHTML_tests_innerHTML_1 32'; Container: 'caption';
      Input: '<span><thead><span>';
      Tree: '#document'#10'| <span>'#10'|   <span>'),
    (Name: 'innerHTML_tests_innerHTML_1 33'; Container: 'caption';
      Input: '<span><th><span>';
      Tree: '#document'#10'| <span>'#10'|   <span>'),
    (Name: 'innerHTML_tests_innerHTML_1 34'; Container: 'caption';
      Input: '<span><tr><span>';
      Tree: '#document'#10'| <span>'#10'|   <span>'),
    (Name: 'innerHTML_tests_innerHTML_1 35'; Container: 'caption';
      Input: '<span></table><span>';
      Tree: '#document'#10'| <span>'#10'|   <span>'),
    (Name: 'innerHTML_tests_innerHTML_1 36'; Container: 'colgroup';
      Input: '</colgroup><col>';
      Tree: '#document'#10'| <col>'),
    (Name: 'innerHTML_tests_innerHTML_1 37'; Container: 'colgroup';
      Input: '<a><col>';
      Tree: '#document'#10'| <col>'),
    (Name: 'innerHTML_tests_innerHTML_1 38'; Container: 'tbody';
      Input: '<caption><a>';
      Tree: '#document'#10'| <a>'),
    (Name: 'innerHTML_tests_innerHTML_1 39'; Container: 'tbody';
      Input: '<col><a>';
      Tree: '#document'#10'| <a>'),
    (Name: 'innerHTML_tests_innerHTML_1 40'; Container: 'tbody';
      Input: '<colgroup><a>';
      Tree: '#document'#10'| <a>'),
    (Name: 'innerHTML_tests_innerHTML_1 41'; Container: 'tbody';
      Input: '<tbody><a>';
      Tree: '#document'#10'| <a>'),
    (Name: 'innerHTML_tests_innerHTML_1 42'; Container: 'tbody';
      Input: '<tfoot><a>';
      Tree: '#document'#10'| <a>'),
    (Name: 'innerHTML_tests_innerHTML_1 43'; Container: 'tbody';
      Input: '<thead><a>';
      Tree: '#document'#10'| <a>'),
    (Name: 'innerHTML_tests_innerHTML_1 44'; Container: 'tbody';
      Input: '</table><a>';
      Tree: '#document'#10'| <a>'),
    (Name: 'innerHTML_tests_innerHTML_1 45'; Container: 'tbody';
      Input: '<a><tr>';
      Tree: '#document'#10'| <a>'#10'| <tr>'),
    (Name: 'innerHTML_tests_innerHTML_1 46'; Container: 'tbody';
      Input: '<a><td>';
      Tree: '#document'#10'| <a>'#10'| <tr>'#10'|   <td>'),
    (Name: 'innerHTML_tests_innerHTML_1 47'; Container: 'tbody';
      Input: '<td><table><tbody><a><tr>';
      Tree: '#document'#10'| <tr>'#10'|   <td>'#10'|     <a>'#10'|     <table>'#10'|       <tbody>'#10'|         ' +
      '<tr>'),
    (Name: 'innerHTML_tests_innerHTML_1 48'; Container: 'tr';
      Input: '</tr><td>';
      Tree: '#document'#10'| <td>'),
    (Name: 'innerHTML_tests_innerHTML_1 49'; Container: 'tr';
      Input: '<td><table><a><tr></tr><tr>';
      Tree: '#document'#10'| <td>'#10'|   <a>'#10'|   <table>'#10'|     <tbody>'#10'|       <tr>'#10'|       <tr>'),
    (Name: 'innerHTML_tests_innerHTML_1 50'; Container: 'tr';
      Input: '<caption><td>';
      Tree: '#document'#10'| <td>'),
    (Name: 'innerHTML_tests_innerHTML_1 51'; Container: 'tr';
      Input: '<col><td>';
      Tree: '#document'#10'| <td>'),
    (Name: 'innerHTML_tests_innerHTML_1 52'; Container: 'tr';
      Input: '<colgroup><td>';
      Tree: '#document'#10'| <td>'),
    (Name: 'innerHTML_tests_innerHTML_1 53'; Container: 'tr';
      Input: '<tbody><td>';
      Tree: '#document'#10'| <td>'),
    (Name: 'innerHTML_tests_innerHTML_1 54'; Container: 'tr';
      Input: '<tfoot><td>';
      Tree: '#document'#10'| <td>'),
    (Name: 'innerHTML_tests_innerHTML_1 55'; Container: 'tr';
      Input: '<thead><td>';
      Tree: '#document'#10'| <td>'),
    (Name: 'innerHTML_tests_innerHTML_1 56'; Container: 'tr';
      Input: '<tr><td>';
      Tree: '#document'#10'| <td>'),
    (Name: 'innerHTML_tests_innerHTML_1 57'; Container: 'tr';
      Input: '</table><td>';
      Tree: '#document'#10'| <td>'),
    (Name: 'innerHTML_tests_innerHTML_1 58'; Container: 'tr';
      Input: '<td><table></table><td>';
      Tree: '#document'#10'| <td>'#10'|   <table>'#10'| <td>'),
    (Name: 'innerHTML_tests_innerHTML_1 59'; Container: 'td';
      Input: '<caption><a>';
      Tree: '#document'#10'| <a>'),
    (Name: 'innerHTML_tests_innerHTML_1 60'; Container: 'td';
      Input: '<col><a>';
      Tree: '#document'#10'| <a>'),
    (Name: 'innerHTML_tests_innerHTML_1 61'; Container: 'td';
      Input: '<colgroup><a>';
      Tree: '#document'#10'| <a>'),
    (Name: 'innerHTML_tests_innerHTML_1 62'; Container: 'td';
      Input: '<tbody><a>';
      Tree: '#document'#10'| <a>'),
    (Name: 'innerHTML_tests_innerHTML_1 63'; Container: 'td';
      Input: '<tfoot><a>';
      Tree: '#document'#10'| <a>'),
    (Name: 'innerHTML_tests_innerHTML_1 64'; Container: 'td';
      Input: '<th><a>';
      Tree: '#document'#10'| <a>'),
    (Name: 'innerHTML_tests_innerHTML_1 65'; Container: 'td';
      Input: '<thead><a>';
      Tree: '#document'#10'| <a>'),
    (Name: 'innerHTML_tests_innerHTML_1 66'; Container: 'td';
      Input: '<tr><a>';
      Tree: '#document'#10'| <a>'),
    (Name: 'innerHTML_tests_innerHTML_1 67'; Container: 'td';
      Input: '</table><a>';
      Tree: '#document'#10'| <a>'),
    (Name: 'innerHTML_tests_innerHTML_1 68'; Container: 'td';
      Input: '</tbody><a>';
      Tree: '#document'#10'| <a>'),
    (Name: 'innerHTML_tests_innerHTML_1 69'; Container: 'td';
      Input: '</td><a>';
      Tree: '#document'#10'| <a>'),
    (Name: 'innerHTML_tests_innerHTML_1 70'; Container: 'td';
      Input: '</tfoot><a>';
      Tree: '#document'#10'| <a>'),
    (Name: 'innerHTML_tests_innerHTML_1 71'; Container: 'td';
      Input: '</thead><a>';
      Tree: '#document'#10'| <a>'),
    (Name: 'innerHTML_tests_innerHTML_1 72'; Container: 'td';
      Input: '</th><a>';
      Tree: '#document'#10'| <a>'),
    (Name: 'innerHTML_tests_innerHTML_1 73'; Container: 'td';
      Input: '</tr><a>';
      Tree: '#document'#10'| <a>'),
    (Name: 'innerHTML_tests_innerHTML_1 74'; Container: 'td';
      Input: '<table><td><td>';
      Tree: '#document'#10'| <table>'#10'|   <tbody>'#10'|     <tr>'#10'|       <td>'#10'|       <td>'),
    (Name: 'innerHTML_tests_innerHTML_1 75'; Container: 'select';
      Input: '</select><option>';
      Tree: '#document'#10'| <option>'),
    (Name: 'innerHTML_tests_innerHTML_1 76'; Container: 'select';
      Input: '<input><option>';
      Tree: '#document'#10'| <input>'#10'| <option>'),
    (Name: 'innerHTML_tests_innerHTML_1 77'; Container: 'select';
      Input: '<keygen><option>';
      Tree: '#document'#10'| <keygen>'#10'| <option>'),
    (Name: 'innerHTML_tests_innerHTML_1 78'; Container: 'select';
      Input: '<textarea><option>';
      Tree: '#document'#10'| <textarea>'#10'|   "<option>"'),
    (Name: 'innerHTML_tests_innerHTML_1 79'; Container: 'html';
      Input: '</html><!--abc-->';
      Tree: '#document'#10'| <head>'#10'| <body>'#10'| <!-- abc -->'),
    (Name: 'innerHTML_tests_innerHTML_1 80'; Container: 'frameset';
      Input: '</frameset><frame>';
      Tree: '#document'#10'| <frame>'),
    (Name: 'innerHTML_tests_innerHTML_1 81'; Container: 'html';
      Input: '';
      Tree: '#document'#10'| <head>'#10'| <body>'),
    (Name: 'innerHTML_webkit02 1'; Container: 'div';
      Input: '<b><em><dcell><postfield><postfield><postfield><postfield><missing_glyph><missing_glyph><missing_gly' +
      'ph><missing_glyph><hkern><aside></b></em>';
      Tree: '#document'#10'| <b>'#10'|   <em>'#10'|     <dcell>'#10'|       <postfield>'#10'|         <postfield>' +
      #10'|           <postfield>'#10'|             <postfield>'#10'|               <missing_glyph>'#10'|  ' +
      '               <missing_glyph>'#10'|                   <missing_glyph>'#10'|                     <mi' +
      'ssing_glyph>'#10'|                       <hkern>'#10'| <aside>'#10'|   <b>'),
    (Name: 'innerHTML_webkit02 2'; Container: 'div';
      Input: '<b><em><foo><foo><foo><foo><foo><foo><foo><foo><foo><foo><aside></b></em>';
      Tree: '#document'#10'| <b>'#10'|   <em>'#10'|     <foo>'#10'|       <foo>'#10'|         <foo>'#10'|        ' +
      '   <foo>'#10'|             <foo>'#10'|               <foo>'#10'|                 <foo>'#10'|        ' +
      '           <foo>'#10'|                     <foo>'#10'|                       <foo>'#10'| <aside>'#10 +
      '|   <b>'),
    (Name: 'innerHTML_webkit02 3'; Container: 'div';
      Input: '<b><em><foo><foob><foob><foob><foob><fooc><fooc><fooc><fooc><food><aside></b></em>';
      Tree: '#document'#10'| <b>'#10'|   <em>'#10'|     <foo>'#10'|       <foob>'#10'|         <foob>'#10'|      ' +
      '     <foob>'#10'|             <foob>'#10'|               <fooc>'#10'|                 <fooc>'#10'|  ' +
      '                 <fooc>'#10'|                     <fooc>'#10'|                       <food>'#10'| <a' +
      'side>'#10'|   <b>'),
    (Name: 'innerHTML_webkit02 4'; Container: 'select';
      Input: '<option><XH<optgroup></optgroup>';
      Tree: '#document'#10'| <option>'#10'|   <xh<optgroup>'),
    (Name: 'isindex 1'; Container: '';
      Input: '<isindex>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <isindex>'),
    (Name: 'isindex 2'; Container: '';
      Input: '<isindex name="A" action="B" prompt="C" foo="D">';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <isindex>'#10'|       action="B"'#10'|' +
      '       foo="D"'#10'|       name="A"'#10'|       prompt="C"'),
    (Name: 'isindex 3'; Container: '';
      Input: '<form><isindex>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <form>'#10'|       <isindex>'),
    (Name: 'isindex 4'; Container: '';
      Input: '<!doctype html><isindex>x</isindex>x';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <isindex>'#10'|' +
      '       "x"'#10'|     "x"'),
    (Name: 'main-element 1'; Container: '';
      Input: '<!doctype html><p>foo<main>bar<p>baz';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' "foo"'#10'|     <main>'#10'|       "bar"'#10'|       <p>'#10'|         "baz"'),
    (Name: 'main-element 2'; Container: '';
      Input: '<!doctype html><main><p>foo</main>bar';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <main>'#10'|   ' +
      '    <p>'#10'|         "foo"'#10'|     "bar"'),
    (Name: 'main-element 3'; Container: '';
      Input: '<!DOCTYPE html>xxx<svg><x><g><a><main><b>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "xxx"'#10'|    ' +
      ' <svg svg>'#10'|       <svg x>'#10'|         <svg g>'#10'|           <svg a>'#10'|             <svg ' +
      'main>'#10'|     <b>'),
    (Name: 'menuitem-element 1'; Container: '';
      Input: '<menuitem>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <menuitem>'),
    (Name: 'menuitem-element 2'; Container: '';
      Input: '</menuitem>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'menuitem-element 3'; Container: '';
      Input: '<!DOCTYPE html><body><menuitem>A';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <menuitem>'#10'|' +
      '       "A"'),
    (Name: 'menuitem-element 4'; Container: '';
      Input: '<!DOCTYPE html><body><menuitem>A<menuitem>B';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <menuitem>'#10'|' +
      '       "A"'#10'|       <menuitem>'#10'|         "B"'),
    (Name: 'menuitem-element 5'; Container: '';
      Input: '<!DOCTYPE html><body><menuitem>A<menu>B</menu>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <menuitem>'#10'|' +
      '       "A"'#10'|       <menu>'#10'|         "B"'),
    (Name: 'menuitem-element 6'; Container: '';
      Input: '<!DOCTYPE html><body><menuitem>A<hr>B';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <menuitem>'#10'|' +
      '       "A"'#10'|       <hr>'#10'|       "B"'),
    (Name: 'menuitem-element 7'; Container: '';
      Input: '<!DOCTYPE html><li><menuitem><li>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <li>'#10'|     ' +
      '  <menuitem>'#10'|     <li>'),
    (Name: 'menuitem-element 8'; Container: '';
      Input: '<!DOCTYPE html><menuitem><p></menuitem>x';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <menuitem>'#10'|' +
      '       <p>'#10'|         "x"'),
    (Name: 'menuitem-element 9'; Container: '';
      Input: '<!DOCTYPE html><p><b></p><menuitem>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' <b>'#10'|     <b>'#10'|       <menuitem>'),
    (Name: 'menuitem-element 10'; Container: '';
      Input: '<!DOCTYPE html><menuitem><asdf></menuitem>x';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <menuitem>'#10'|' +
      '       <asdf>'#10'|     "x"'),
    (Name: 'menuitem-element 11'; Container: '';
      Input: '<!DOCTYPE html></menuitem>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'menuitem-element 12'; Container: '';
      Input: '<!DOCTYPE html><html></menuitem>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'menuitem-element 13'; Container: '';
      Input: '<!DOCTYPE html><head></menuitem>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'menuitem-element 14'; Container: '';
      Input: '<!DOCTYPE html><select><menuitem></select>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'#10'| ' +
      '      <menuitem>'),
    (Name: 'menuitem-element 15'; Container: '';
      Input: '<!DOCTYPE html><option><menuitem>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <option>'#10'| ' +
      '      <menuitem>'),
    (Name: 'menuitem-element 16'; Container: '';
      Input: '<!DOCTYPE html><menuitem><option>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <menuitem>'#10'|' +
      '       <option>'),
    (Name: 'menuitem-element 17'; Container: '';
      Input: '<!DOCTYPE html><menuitem></body>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <menuitem>'),
    (Name: 'menuitem-element 18'; Container: '';
      Input: '<!DOCTYPE html><menuitem></html>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <menuitem>'),
    (Name: 'menuitem-element 19'; Container: '';
      Input: '<!DOCTYPE html><menuitem><p>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <menuitem>'#10'|' +
      '       <p>'),
    (Name: 'menuitem-element 20'; Container: '';
      Input: '<!DOCTYPE html><menuitem><li>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <menuitem>'#10'|' +
      '       <li>'),
    (Name: 'namespace-sensitivity 1'; Container: '';
      Input: '<body><table><tr><td><svg><td><foreignObject><span></td>Foo';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "Foo"'#10'|     <table>'#10'|       <' +
      'tbody>'#10'|         <tr>'#10'|           <td>'#10'|             <svg svg>'#10'|               <svg ' +
      'td>'#10'|                 <svg foreignObject>'#10'|                   <span>'),
    (Name: 'pending-spec-changes-plain-text-unsafe 1'; Container: '';
      Input: '<body><table>'#0'filler'#0'text'#0;
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "fillertext"'#10'|     <table>'),
    (Name: 'pending-spec-changes 1'; Container: '';
      Input: '<input type="hidden"><frameset>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <frameset>'),
    (Name: 'pending-spec-changes 2'; Container: '';
      Input: '<!DOCTYPE html><table><caption><svg>foo</table>bar';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|  ' +
      '     <caption>'#10'|         <svg svg>'#10'|           "foo"'#10'|     "bar"'),
    (Name: 'pending-spec-changes 3'; Container: '';
      Input: '<table><tr><td><svg><desc><td></desc><circle>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <tbody>'#10'|    ' +
      '     <tr>'#10'|           <td>'#10'|             <svg svg>'#10'|               <svg desc>'#10'|     ' +
      '      <td>'#10'|             <circle>'),
    (Name: 'plain-text-unsafe 1'; Container: '';
      Input: 'FOO&#x000D;ZOO';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO'#13'ZOO"'),
    (Name: 'plain-text-unsafe 2'; Container: '';
      Input: '<html>'#0'<frameset></frameset>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <frameset>'),
    (Name: 'plain-text-unsafe 3'; Container: '';
      Input: '<html> '#0' <frameset></frameset>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <frameset>'),
    (Name: 'plain-text-unsafe 4'; Container: '';
      Input: '<html>a'#0'a<frameset></frameset>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "aa"'),
    (Name: 'plain-text-unsafe 5'; Container: '';
      Input: '<html>'#0#0'<frameset></frameset>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <frameset>'),
    (Name: 'plain-text-unsafe 6'; Container: '';
      Input: '<html>'#0#10'<frameset></frameset>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <frameset>'),
    (Name: 'plain-text-unsafe 7'; Container: '';
      Input: '<html><select>'#0;
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'),
    (Name: 'plain-text-unsafe 8'; Container: '';
      Input: #0;
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'plain-text-unsafe 9'; Container: '';
      Input: '<body>'#0;
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'plain-text-unsafe 10'; Container: '';
      Input: '<plaintext>'#0'filler'#0'text'#0;
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <plaintext>'#10'|       "'#239#191#189 +
      'filler'#239#191#189'text'#239#191#189'"'),
    (Name: 'plain-text-unsafe 11'; Container: '';
      Input: '<svg><![CDATA['#0'filler'#0'text'#0']]>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|       "'#239#191#189'f' +
      'iller'#239#191#189'text'#239#191#189'"'),
    (Name: 'plain-text-unsafe 12'; Container: '';
      Input: '<body><!'#0'>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <!-- '#239#191#189' -->'),
    (Name: 'plain-text-unsafe 13'; Container: '';
      Input: '<body><!'#0'filler'#0'text>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <!-- '#239#191#189'filler'#239#191#189 +
      'text -->'),
    (Name: 'plain-text-unsafe 14'; Container: '';
      Input: '<body><svg><foreignObject>'#0'filler'#0'text';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|       <svg foreignObj' +
      'ect>'#10'|         "fillertext"'),
    (Name: 'plain-text-unsafe 15'; Container: '';
      Input: '<svg>'#0'filler'#0'text';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|       "'#239#191#189'f' +
      'iller'#239#191#189'text"'),
    (Name: 'plain-text-unsafe 16'; Container: '';
      Input: '<svg>'#0'<frameset>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|       "'#239#191#189'"' +
      #10'|       <svg frameset>'),
    (Name: 'plain-text-unsafe 17'; Container: '';
      Input: '<svg>'#0' <frameset>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|       "'#239#191#189' ' +
      '"'#10'|       <svg frameset>'),
    (Name: 'plain-text-unsafe 18'; Container: '';
      Input: '<svg>'#0'a<frameset>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|       "'#239#191#189'a' +
      '"'#10'|       <svg frameset>'),
    (Name: 'plain-text-unsafe 19'; Container: '';
      Input: '<svg>'#0'</svg><frameset>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <frameset>'),
    (Name: 'plain-text-unsafe 20'; Container: '';
      Input: '<svg>'#0' </svg><frameset>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <frameset>'),
    (Name: 'plain-text-unsafe 21'; Container: '';
      Input: '<svg>'#0'a</svg><frameset>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|       "'#239#191#189'a' +
      '"'),
    (Name: 'plain-text-unsafe 22'; Container: '';
      Input: '<svg><path></path></svg><frameset>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <frameset>'),
    (Name: 'plain-text-unsafe 23'; Container: '';
      Input: '<svg><p><frameset>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <frameset>'),
    (Name: 'plain-text-unsafe 24'; Container: '';
      Input: '<!DOCTYPE html><pre>'#13#10#13#10'A</pre>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <pre>'#10'|    ' +
      '   "'#10'A"'),
    (Name: 'plain-text-unsafe 25'; Container: '';
      Input: '<!DOCTYPE html><pre>'#13#13'A</pre>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <pre>'#10'|    ' +
      '   "'#10'A"'),
    (Name: 'plain-text-unsafe 26'; Container: '';
      Input: '<!DOCTYPE html><pre>'#13'A</pre>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <pre>'#10'|    ' +
      '   "A"'),
    (Name: 'plain-text-unsafe 27'; Container: '';
      Input: '<!DOCTYPE html><table><tr><td><math><mtext>'#0'a';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|  ' +
      '     <tbody>'#10'|         <tr>'#10'|           <td>'#10'|             <math math>'#10'|            ' +
      '   <math mtext>'#10'|                 "a"'),
    (Name: 'plain-text-unsafe 28'; Container: '';
      Input: '<!DOCTYPE html><table><tr><td><svg><foreignObject>'#0'a';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|  ' +
      '     <tbody>'#10'|         <tr>'#10'|           <td>'#10'|             <svg svg>'#10'|              ' +
      ' <svg foreignObject>'#10'|                 "a"'),
    (Name: 'plain-text-unsafe 29'; Container: '';
      Input: '<!DOCTYPE html><math><mi>a'#0'b';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'#10 +
      '|       <math mi>'#10'|         "ab"'),
    (Name: 'plain-text-unsafe 30'; Container: '';
      Input: '<!DOCTYPE html><math><mo>a'#0'b';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'#10 +
      '|       <math mo>'#10'|         "ab"'),
    (Name: 'plain-text-unsafe 31'; Container: '';
      Input: '<!DOCTYPE html><math><mn>a'#0'b';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'#10 +
      '|       <math mn>'#10'|         "ab"'),
    (Name: 'plain-text-unsafe 32'; Container: '';
      Input: '<!DOCTYPE html><math><ms>a'#0'b';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'#10 +
      '|       <math ms>'#10'|         "ab"'),
    (Name: 'plain-text-unsafe 33'; Container: '';
      Input: '<!DOCTYPE html><math><mtext>a'#0'b';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'#10 +
      '|       <math mtext>'#10'|         "ab"'),
    (Name: 'quirks01 1'; Container: '';
      Input: '<!DOCTYPE html PUBLIC "-//W3C//DTD XHTML 1.0 Frameset//EN"'#10'"http://www.w3.org/TR/xhtml1/DTD/xhtm' +
      'l1-frameset.dtd"><p><table>';
      Tree: '#document'#10'| <!DOCTYPE html "-//W3C//DTD XHTML 1.0 Frameset//EN" "http://www.w3.org/TR/xhtml1/DTD' +
      '/xhtml1-frameset.dtd">'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|     <table>'),
    (Name: 'quirks01 2'; Container: '';
      Input: '<!DOCTYPE html SYSTEM "http://www.ibm.com/data/dtd/v11/ibmxhtml1-transitional.dtd"><p><table>';
      Tree: '#document'#10'| <!DOCTYPE html "" "http://www.ibm.com/data/dtd/v11/ibmxhtml1-transitional.dtd">'#10'|' +
      ' <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|       <table>'),
    (Name: 'quirks01 3'; Container: '';
      Input: '<!DOCTYPE html PUBLIC "html"><p><table>';
      Tree: '#document'#10'| <!DOCTYPE html "html" "">'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10 +
      '|       <table>'),
    (Name: 'quirks01 4'; Container: '';
      Input: '<!DOCTYPE HTML PUBLIC "-//W3C//DTD HTML 3.2//EN"'#10'   "http://www.w3.org/TR/html4/strict.dtd"><p><' +
      'table>';
      Tree: '#document'#10'| <!DOCTYPE html "-//W3C//DTD HTML 3.2//EN" "http://www.w3.org/TR/html4/strict.dtd">'#10 +
      '| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|       <table>'),
    (Name: 'ruby 1'; Container: '';
      Input: '<html><ruby>a<rb>b<rb></ruby></html>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <ruby>'#10'|       "a"'#10'|       <r' +
      'b>'#10'|         "b"'#10'|       <rb>'),
    (Name: 'ruby 2'; Container: '';
      Input: '<html><ruby>a<rb>b<rt></ruby></html>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <ruby>'#10'|       "a"'#10'|       <r' +
      'b>'#10'|         "b"'#10'|       <rt>'),
    (Name: 'ruby 3'; Container: '';
      Input: '<html><ruby>a<rb>b<rtc></ruby></html>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <ruby>'#10'|       "a"'#10'|       <r' +
      'b>'#10'|         "b"'#10'|       <rtc>'),
    (Name: 'ruby 4'; Container: '';
      Input: '<html><ruby>a<rb>b<rp></ruby></html>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <ruby>'#10'|       "a"'#10'|       <r' +
      'b>'#10'|         "b"'#10'|       <rp>'),
    (Name: 'ruby 5'; Container: '';
      Input: '<html><ruby>a<rb>b<span></ruby></html>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <ruby>'#10'|       "a"'#10'|       <r' +
      'b>'#10'|         "b"'#10'|         <span>'),
    (Name: 'ruby 6'; Container: '';
      Input: '<html><ruby>a<rt>b<rb></ruby></html>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <ruby>'#10'|       "a"'#10'|       <r' +
      't>'#10'|         "b"'#10'|       <rb>'),
    (Name: 'ruby 7'; Container: '';
      Input: '<html><ruby>a<rt>b<rt></ruby></html>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <ruby>'#10'|       "a"'#10'|       <r' +
      't>'#10'|         "b"'#10'|       <rt>'),
    (Name: 'ruby 8'; Container: '';
      Input: '<html><ruby>a<rt>b<rtc></ruby></html>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <ruby>'#10'|       "a"'#10'|       <r' +
      't>'#10'|         "b"'#10'|       <rtc>'),
    (Name: 'ruby 9'; Container: '';
      Input: '<html><ruby>a<rt>b<rp></ruby></html>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <ruby>'#10'|       "a"'#10'|       <r' +
      't>'#10'|         "b"'#10'|       <rp>'),
    (Name: 'ruby 10'; Container: '';
      Input: '<html><ruby>a<rt>b<span></ruby></html>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <ruby>'#10'|       "a"'#10'|       <r' +
      't>'#10'|         "b"'#10'|         <span>'),
    (Name: 'ruby 11'; Container: '';
      Input: '<html><ruby>a<rtc>b<rb></ruby></html>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <ruby>'#10'|       "a"'#10'|       <r' +
      'tc>'#10'|         "b"'#10'|       <rb>'),
    (Name: 'ruby 12'; Container: '';
      Input: '<html><ruby>a<rtc>b<rt>c<rt>d</ruby></html>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <ruby>'#10'|       "a"'#10'|       <r' +
      'tc>'#10'|         "b"'#10'|         <rt>'#10'|           "c"'#10'|         <rt>'#10'|           "d"'),
    (Name: 'ruby 13'; Container: '';
      Input: '<html><ruby>a<rtc>b<rtc></ruby></html>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <ruby>'#10'|       "a"'#10'|       <r' +
      'tc>'#10'|         "b"'#10'|       <rtc>'),
    (Name: 'ruby 14'; Container: '';
      Input: '<html><ruby>a<rtc>b<rp></ruby></html>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <ruby>'#10'|       "a"'#10'|       <r' +
      'tc>'#10'|         "b"'#10'|         <rp>'),
    (Name: 'ruby 15'; Container: '';
      Input: '<html><ruby>a<rtc>b<span></ruby></html>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <ruby>'#10'|       "a"'#10'|       <r' +
      'tc>'#10'|         "b"'#10'|         <span>'),
    (Name: 'ruby 16'; Container: '';
      Input: '<html><ruby>a<rp>b<rb></ruby></html>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <ruby>'#10'|       "a"'#10'|       <r' +
      'p>'#10'|         "b"'#10'|       <rb>'),
    (Name: 'ruby 17'; Container: '';
      Input: '<html><ruby>a<rp>b<rt></ruby></html>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <ruby>'#10'|       "a"'#10'|       <r' +
      'p>'#10'|         "b"'#10'|       <rt>'),
    (Name: 'ruby 18'; Container: '';
      Input: '<html><ruby>a<rp>b<rtc></ruby></html>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <ruby>'#10'|       "a"'#10'|       <r' +
      'p>'#10'|         "b"'#10'|       <rtc>'),
    (Name: 'ruby 19'; Container: '';
      Input: '<html><ruby>a<rp>b<rp></ruby></html>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <ruby>'#10'|       "a"'#10'|       <r' +
      'p>'#10'|         "b"'#10'|       <rp>'),
    (Name: 'ruby 20'; Container: '';
      Input: '<html><ruby>a<rp>b<span></ruby></html>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <ruby>'#10'|       "a"'#10'|       <r' +
      'p>'#10'|         "b"'#10'|         <span>'),
    (Name: 'ruby 21'; Container: '';
      Input: '<html><ruby><rtc><ruby>a<rb>b<rt></ruby></ruby></html>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <ruby>'#10'|       <rtc>'#10'|       ' +
      '  <ruby>'#10'|           "a"'#10'|           <rb>'#10'|             "b"'#10'|           <rt>'),
    (Name: 'scriptdata01 1'; Container: '';
      Input: 'FOO<script>''Hello''</script>BAR';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO"'#10'|     <script>'#10'|       ' +
      '"''Hello''"'#10'|     "BAR"'),
    (Name: 'scriptdata01 2'; Container: '';
      Input: 'FOO<script></script>BAR';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO"'#10'|     <script>'#10'|     "B' +
      'AR"'),
    (Name: 'scriptdata01 3'; Container: '';
      Input: 'FOO<script></script >BAR';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO"'#10'|     <script>'#10'|     "B' +
      'AR"'),
    (Name: 'scriptdata01 4'; Container: '';
      Input: 'FOO<script></script/>BAR';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO"'#10'|     <script>'#10'|     "B' +
      'AR"'),
    (Name: 'scriptdata01 5'; Container: '';
      Input: 'FOO<script></script/ >BAR';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO"'#10'|     <script>'#10'|     "B' +
      'AR"'),
    (Name: 'scriptdata01 6'; Container: '';
      Input: 'FOO<script type="text/plain"></scriptx>BAR';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO"'#10'|     <script>'#10'|       ' +
      'type="text/plain"'#10'|       "</scriptx>BAR"'),
    (Name: 'scriptdata01 7'; Container: '';
      Input: 'FOO<script></script foo=">" dd>BAR';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO"'#10'|     <script>'#10'|     "B' +
      'AR"'),
    (Name: 'scriptdata01 8'; Container: '';
      Input: 'FOO<script>''<''</script>BAR';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO"'#10'|     <script>'#10'|       ' +
      '"''<''"'#10'|     "BAR"'),
    (Name: 'scriptdata01 9'; Container: '';
      Input: 'FOO<script>''<!''</script>BAR';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO"'#10'|     <script>'#10'|       ' +
      '"''<!''"'#10'|     "BAR"'),
    (Name: 'scriptdata01 10'; Container: '';
      Input: 'FOO<script>''<!-''</script>BAR';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO"'#10'|     <script>'#10'|       ' +
      '"''<!-''"'#10'|     "BAR"'),
    (Name: 'scriptdata01 11'; Container: '';
      Input: 'FOO<script>''<!--''</script>BAR';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO"'#10'|     <script>'#10'|       ' +
      '"''<!--''"'#10'|     "BAR"'),
    (Name: 'scriptdata01 12'; Container: '';
      Input: 'FOO<script>''<!---''</script>BAR';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO"'#10'|     <script>'#10'|       ' +
      '"''<!---''"'#10'|     "BAR"'),
    (Name: 'scriptdata01 13'; Container: '';
      Input: 'FOO<script>''<!-->''</script>BAR';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO"'#10'|     <script>'#10'|       ' +
      '"''<!-->''"'#10'|     "BAR"'),
    (Name: 'scriptdata01 14'; Container: '';
      Input: 'FOO<script>''<!-- potato''</script>BAR';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO"'#10'|     <script>'#10'|       ' +
      '"''<!-- potato''"'#10'|     "BAR"'),
    (Name: 'scriptdata01 15'; Container: '';
      Input: 'FOO<script>''<!-- <sCrIpt''</script>BAR';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO"'#10'|     <script>'#10'|       ' +
      '"''<!-- <sCrIpt''"'#10'|     "BAR"'),
    (Name: 'scriptdata01 16'; Container: '';
      Input: 'FOO<script type="text/plain">''<!-- <sCrIpt>''</script>BAR';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO"'#10'|     <script>'#10'|       ' +
      'type="text/plain"'#10'|       "''<!-- <sCrIpt>''</script>BAR"'),
    (Name: 'scriptdata01 17'; Container: '';
      Input: 'FOO<script type="text/plain">''<!-- <sCrIpt> -''</script>BAR';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO"'#10'|     <script>'#10'|       ' +
      'type="text/plain"'#10'|       "''<!-- <sCrIpt> -''</script>BAR"'),
    (Name: 'scriptdata01 18'; Container: '';
      Input: 'FOO<script type="text/plain">''<!-- <sCrIpt> --''</script>BAR';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO"'#10'|     <script>'#10'|       ' +
      'type="text/plain"'#10'|       "''<!-- <sCrIpt> --''</script>BAR"'),
    (Name: 'scriptdata01 19'; Container: '';
      Input: 'FOO<script>''<!-- <sCrIpt> -->''</script>BAR';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO"'#10'|     <script>'#10'|       ' +
      '"''<!-- <sCrIpt> -->''"'#10'|     "BAR"'),
    (Name: 'scriptdata01 20'; Container: '';
      Input: 'FOO<script type="text/plain">''<!-- <sCrIpt> --!>''</script>BAR';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO"'#10'|     <script>'#10'|       ' +
      'type="text/plain"'#10'|       "''<!-- <sCrIpt> --!>''</script>BAR"'),
    (Name: 'scriptdata01 21'; Container: '';
      Input: 'FOO<script type="text/plain">''<!-- <sCrIpt> -- >''</script>BAR';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO"'#10'|     <script>'#10'|       ' +
      'type="text/plain"'#10'|       "''<!-- <sCrIpt> -- >''</script>BAR"'),
    (Name: 'scriptdata01 22'; Container: '';
      Input: 'FOO<script type="text/plain">''<!-- <sCrIpt ''</script>BAR';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO"'#10'|     <script>'#10'|       ' +
      'type="text/plain"'#10'|       "''<!-- <sCrIpt ''</script>BAR"'),
    (Name: 'scriptdata01 23'; Container: '';
      Input: 'FOO<script type="text/plain">''<!-- <sCrIpt/''</script>BAR';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO"'#10'|     <script>'#10'|       ' +
      'type="text/plain"'#10'|       "''<!-- <sCrIpt/''</script>BAR"'),
    (Name: 'scriptdata01 24'; Container: '';
      Input: 'FOO<script type="text/plain">''<!-- <sCrIpt\''</script>BAR';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO"'#10'|     <script>'#10'|       ' +
      'type="text/plain"'#10'|       "''<!-- <sCrIpt\''"'#10'|     "BAR"'),
    (Name: 'scriptdata01 25'; Container: '';
      Input: 'FOO<script type="text/plain">''<!-- <sCrIpt/''</script>BAR</script>QUX';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO"'#10'|     <script>'#10'|       ' +
      'type="text/plain"'#10'|       "''<!-- <sCrIpt/''</script>BAR"'#10'|     "QUX"'),
    (Name: 'scriptdata01 26'; Container: '';
      Input: 'FOO<script><!--<script>-></script>--></script>QUX';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "FOO"'#10'|     <script>'#10'|       ' +
      '"<!--<script>-></script>-->"'#10'|     "QUX"'),
    (Name: 'scripted_adoption01 1'; Container: '';
      Input: '<p><b id="A"><script>document.getElementById("A").id = "B"</script></p>TEXT</b>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|       <b>'#10'|         id=' +
      '"B"'#10'|         <script>'#10'|           "document.getElementById("A").id = "B""'#10'|     <b>'#10 +
      '|       id="A"'#10'|       "TEXT"'),
    (Name: 'scripted_ark 1'; Container: '';
      Input: '<p><font size=4><font size=4><font size=4><script>document.getElementsByTagName("font")[2].setAttrib' +
      'ute("size", "5");</script><font size=4><p>X';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|       <font>'#10'|         ' +
      'size="4"'#10'|         <font>'#10'|           size="4"'#10'|           <font>'#10'|             size' +
      '="5"'#10'|             <script>'#10'|               "document.getElementsByTagName("font")[2].setAtt' +
      'ribute("size", "5");"'#10'|             <font>'#10'|               size="4"'#10'|     <p>'#10'|     ' +
      '  <font>'#10'|         size="4"'#10'|         <font>'#10'|           size="4"'#10'|           <font>' +
      #10'|             size="4"'#10'|             "X"'),
    (Name: 'scripted_webkit01 1'; Container: '';
      Input: '1<script>document.write("2")</script>3';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "1"'#10'|     <script>'#10'|       "d' +
      'ocument.write("2")"'#10'|     "23"'),
    (Name: 'scripted_webkit01 2'; Container: '';
      Input: '1<script>document.write("<script>document.write(''2'')</scr"+ "ipt><script>document.write(''3'')</sc' +
      'r" + "ipt>")</script>4';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "1"'#10'|     <script>'#10'|       "d' +
      'ocument.write("<script>document.write(''2'')</scr"+ "ipt><script>document.write(''3'')</scr" + "ipt>' +
      '")"'#10'|     <script>'#10'|       "document.write(''2'')"'#10'|     "2"'#10'|     <script>'#10'|   ' +
      '    "document.write(''3'')"'#10'|     "34"'),
    (Name: 'search-element 1'; Container: '';
      Input: '<!doctype html><p>foo<search>bar<p>baz';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' "foo"'#10'|     <search>'#10'|       "bar"'#10'|       <p>'#10'|         "baz"'),
    (Name: 'search-element 2'; Container: '';
      Input: '<!doctype html><search><p>foo</search>bar';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <search>'#10'| ' +
      '      <p>'#10'|         "foo"'#10'|     "bar"'),
    (Name: 'search-element 3'; Container: '';
      Input: '<!DOCTYPE html>xxx<svg><x><g><a><search><b>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "xxx"'#10'|    ' +
      ' <svg svg>'#10'|       <svg x>'#10'|         <svg g>'#10'|           <svg a>'#10'|             <svg ' +
      'search>'#10'|     <b>'),
    (Name: 'tables01 1'; Container: '';
      Input: '<table><th>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <tbody>'#10'|    ' +
      '     <tr>'#10'|           <th>'),
    (Name: 'tables01 2'; Container: '';
      Input: '<table><td>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <tbody>'#10'|    ' +
      '     <tr>'#10'|           <td>'),
    (Name: 'tables01 3'; Container: '';
      Input: '<table><col foo=''bar''>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <colgroup>'#10'| ' +
      '        <col>'#10'|           foo="bar"'),
    (Name: 'tables01 4'; Container: '';
      Input: '<table><colgroup></html>foo';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "foo"'#10'|     <table>'#10'|       <' +
      'colgroup>'),
    (Name: 'tables01 5'; Container: '';
      Input: '<table></table><p>foo';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|     <p>'#10'|       "fo' +
      'o"'),
    (Name: 'tables01 6'; Container: '';
      Input: '<table></body></caption></col></colgroup></html></tbody></td></tfoot></th></thead></tr><td>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <tbody>'#10'|    ' +
      '     <tr>'#10'|           <td>'),
    (Name: 'tables01 7'; Container: '';
      Input: '<table><select><option>3</select></table>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'#10'|       <option>'#10'|  ' +
      '       "3"'#10'|     <table>'),
    (Name: 'tables01 8'; Container: '';
      Input: '<table><select><table></table></select></table>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'#10'|     <table>'#10'|     ' +
      '<table>'),
    (Name: 'tables01 9'; Container: '';
      Input: '<table><select></table>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'#10'|     <table>'),
    (Name: 'tables01 10'; Container: '';
      Input: '<table><select><option>A<tr><td>B</td></tr></table>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'#10'|       <option>'#10'|  ' +
      '       "A"'#10'|     <table>'#10'|       <tbody>'#10'|         <tr>'#10'|           <td>'#10'|      ' +
      '       "B"'),
    (Name: 'tables01 11'; Container: '';
      Input: '<table><td></body></caption></col></colgroup></html>foo';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <tbody>'#10'|    ' +
      '     <tr>'#10'|           <td>'#10'|             "foo"'),
    (Name: 'tables01 12'; Container: '';
      Input: '<table><td>A</table>B';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <tbody>'#10'|    ' +
      '     <tr>'#10'|           <td>'#10'|             "A"'#10'|     "B"'),
    (Name: 'tables01 13'; Container: '';
      Input: '<table><tr><caption>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <tbody>'#10'|    ' +
      '     <tr>'#10'|       <caption>'),
    (Name: 'tables01 14'; Container: '';
      Input: '<table><tr></body></caption></col></colgroup></html></td></th><td>foo';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <tbody>'#10'|    ' +
      '     <tr>'#10'|           <td>'#10'|             "foo"'),
    (Name: 'tables01 15'; Container: '';
      Input: '<table><td><tr>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <tbody>'#10'|    ' +
      '     <tr>'#10'|           <td>'#10'|         <tr>'),
    (Name: 'tables01 16'; Container: '';
      Input: '<table><td><button><td>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <tbody>'#10'|    ' +
      '     <tr>'#10'|           <td>'#10'|             <button>'#10'|           <td>'),
    (Name: 'tables01 17'; Container: '';
      Input: '<table><tr><td><svg><desc><td>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <tbody>'#10'|    ' +
      '     <tr>'#10'|           <td>'#10'|             <svg svg>'#10'|               <svg desc>'#10'|     ' +
      '      <td>'),
    (Name: 'tables01 18'; Container: '';
      Input: '<div><table><svg><foreignObject><select><table><s>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       <svg svg>'#10'|    ' +
      '     <svg foreignObject>'#10'|           <select>'#10'|       <table>'#10'|       <s>'#10'|       <t' +
      'able>'),
    (Name: 'tables01 19'; Container: '';
      Input: '<table>a<!doctype html>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "a"'#10'|     <table>'),
    (Name: 'template 1'; Container: '';
      Input: '<body><template>Hello</template>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <template>'#10'|       content'#10'| ' +
      '        "Hello"'),
    (Name: 'template 2'; Container: '';
      Input: '<template>Hello</template>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <template>'#10'|       content'#10'|         "Hello"' +
      #10'|   <body>'),
    (Name: 'template 3'; Container: '';
      Input: '<template></template><div></div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <template>'#10'|       content'#10'|   <body>'#10'| ' +
      '    <div>'),
    (Name: 'template 4'; Container: '';
      Input: '<html><template>Hello</template>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <template>'#10'|       content'#10'|         "Hello"' +
      #10'|   <body>'),
    (Name: 'template 5'; Container: '';
      Input: '<head><template><div></div></template></head>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <template>'#10'|       content'#10'|         <div>'#10 +
      '|   <body>'),
    (Name: 'template 6'; Container: '';
      Input: '<div><template><div><span></template><b>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       <template>'#10'|   ' +
      '      content'#10'|           <div>'#10'|             <span>'#10'|       <b>'),
    (Name: 'template 7'; Container: '';
      Input: '<div><template></div>Hello';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       <template>'#10'|   ' +
      '      content'#10'|           "Hello"'),
    (Name: 'template 8'; Container: '';
      Input: '<div></template></div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'),
    (Name: 'template 9'; Container: '';
      Input: '<table><template></template></table>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <template>'#10'| ' +
      '        content'),
    (Name: 'template 10'; Container: '';
      Input: '<table><template></template></div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <template>'#10'| ' +
      '        content'),
    (Name: 'template 11'; Container: '';
      Input: '<table><div><template></template></div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       <template>'#10'|   ' +
      '      content'#10'|     <table>'),
    (Name: 'template 12'; Container: '';
      Input: '<table><template></template><div></div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|     <table>'#10'|       <' +
      'template>'#10'|         content'),
    (Name: 'template 13'; Container: '';
      Input: '<table>   <template></template></table>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       "   "'#10'|      ' +
      ' <template>'#10'|         content'),
    (Name: 'template 14'; Container: '';
      Input: '<table><tbody><template></template></tbody>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <tbody>'#10'|    ' +
      '     <template>'#10'|           content'),
    (Name: 'template 15'; Container: '';
      Input: '<table><tbody><template></tbody></template>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <tbody>'#10'|    ' +
      '     <template>'#10'|           content'),
    (Name: 'template 16'; Container: '';
      Input: '<table><tbody><template></template></tbody></table>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <tbody>'#10'|    ' +
      '     <template>'#10'|           content'),
    (Name: 'template 17'; Container: '';
      Input: '<table><thead><template></template></thead>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <thead>'#10'|    ' +
      '     <template>'#10'|           content'),
    (Name: 'template 18'; Container: '';
      Input: '<table><tfoot><template></template></tfoot>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <tfoot>'#10'|    ' +
      '     <template>'#10'|           content'),
    (Name: 'template 19'; Container: '';
      Input: '<select><template></template></select>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'#10'|       <template>'#10'|' +
      '         content'),
    (Name: 'template 20'; Container: '';
      Input: '<select><template><option></option></template></select>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'#10'|       <template>'#10'|' +
      '         content'#10'|           <option>'),
    (Name: 'template 21'; Container: '';
      Input: '<template><option></option></select><option></option></template>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <template>'#10'|       content'#10'|         <option' +
      '>'#10'|         <option>'#10'|   <body>'),
    (Name: 'template 22'; Container: '';
      Input: '<select><template></template><option></select>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'#10'|       <template>'#10'|' +
      '         content'#10'|       <option>'),
    (Name: 'template 23'; Container: '';
      Input: '<select><option><template></template></select>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'#10'|       <option>'#10'|  ' +
      '       <template>'#10'|           content'),
    (Name: 'template 24'; Container: '';
      Input: '<select><template>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'#10'|       <template>'#10'|' +
      '         content'),
    (Name: 'template 25'; Container: '';
      Input: '<select><option></option><template>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'#10'|       <option>'#10'|  ' +
      '     <template>'#10'|         content'),
    (Name: 'template 26'; Container: '';
      Input: '<select><option></option><template><option>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'#10'|       <option>'#10'|  ' +
      '     <template>'#10'|         content'#10'|           <option>'),
    (Name: 'template 27'; Container: '';
      Input: '<table><thead><template><td></template></table>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <thead>'#10'|    ' +
      '     <template>'#10'|           content'#10'|             <td>'),
    (Name: 'template 28'; Container: '';
      Input: '<table><template><thead></template></table>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <template>'#10'| ' +
      '        content'#10'|           <thead>'),
    (Name: 'template 29'; Container: '';
      Input: '<body><table><template><td></tr><div></template></table>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <template>'#10'| ' +
      '        content'#10'|           <td>'#10'|             <div>'),
    (Name: 'template 30'; Container: '';
      Input: '<table><template><thead></template></thead></table>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <template>'#10'| ' +
      '        content'#10'|           <thead>'),
    (Name: 'template 31'; Container: '';
      Input: '<table><thead><template><tr></template></table>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <thead>'#10'|    ' +
      '     <template>'#10'|           content'#10'|             <tr>'),
    (Name: 'template 32'; Container: '';
      Input: '<table><template><tr></template></table>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <template>'#10'| ' +
      '        content'#10'|           <tr>'),
    (Name: 'template 33'; Container: '';
      Input: '<table><tr><template><td>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <tbody>'#10'|    ' +
      '     <tr>'#10'|           <template>'#10'|             content'#10'|               <td>'),
    (Name: 'template 34'; Container: '';
      Input: '<table><template><tr><template><td></template></tr></template></table>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <template>'#10'| ' +
      '        content'#10'|           <tr>'#10'|             <template>'#10'|               content'#10'| ' +
      '                <td>'),
    (Name: 'template 35'; Container: '';
      Input: '<table><template><tr><template><td></td></template></tr></template></table>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <template>'#10'| ' +
      '        content'#10'|           <tr>'#10'|             <template>'#10'|               content'#10'| ' +
      '                <td>'),
    (Name: 'template 36'; Container: '';
      Input: '<table><template><td></template>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <template>'#10'| ' +
      '        content'#10'|           <td>'),
    (Name: 'template 37'; Container: '';
      Input: '<body><template><td></td></template>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <template>'#10'|       content'#10'| ' +
      '        <td>'),
    (Name: 'template 38'; Container: '';
      Input: '<body><template><template><tr></tr></template><td></td></template>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <template>'#10'|       content'#10'| ' +
      '        <template>'#10'|           content'#10'|             <tr>'#10'|         <td>'),
    (Name: 'template 39'; Container: '';
      Input: '<table><colgroup><template><col>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <colgroup>'#10'| ' +
      '        <template>'#10'|           content'#10'|             <col>'),
    (Name: 'template 40'; Container: '';
      Input: '<frameset><template><frame></frame></template></frameset>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <frameset>'#10'|     <frame>'),
    (Name: 'template 41'; Container: '';
      Input: '<template><frame></frame></frameset><frame></frame></template>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <template>'#10'|       content'#10'|   <body>'),
    (Name: 'template 42'; Container: '';
      Input: '<template><div><frameset><span></span></div><span></span></template>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <template>'#10'|       content'#10'|         <div>'#10 +
      '|           <span>'#10'|         <span>'#10'|   <body>'),
    (Name: 'template 43'; Container: '';
      Input: '<body><template><div><frameset><span></span></div><span></span></template></body>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <template>'#10'|       content'#10'| ' +
      '        <div>'#10'|           <span>'#10'|         <span>'),
    (Name: 'template 44'; Container: '';
      Input: '<body><template><script>var i = 1;</script><td></td></template>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <template>'#10'|       content'#10'| ' +
      '        <script>'#10'|           "var i = 1;"'#10'|         <td>'),
    (Name: 'template 45'; Container: '';
      Input: '<body><template><tr><div></div></tr></template>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <template>'#10'|       content'#10'| ' +
      '        <tr>'#10'|         <div>'),
    (Name: 'template 46'; Container: '';
      Input: '<body><template><tr></tr><td></td></template>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <template>'#10'|       content'#10'| ' +
      '        <tr>'#10'|         <tr>'#10'|           <td>'),
    (Name: 'template 47'; Container: '';
      Input: '<body><template><td></td></tr><td></td></template>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <template>'#10'|       content'#10'| ' +
      '        <td>'#10'|         <td>'),
    (Name: 'template 48'; Container: '';
      Input: '<body><template><td></td><tbody><td></td></template>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <template>'#10'|       content'#10'| ' +
      '        <td>'#10'|         <td>'),
    (Name: 'template 49'; Container: '';
      Input: '<body><template><td></td><caption></caption><td></td></template>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <template>'#10'|       content'#10'| ' +
      '        <td>'#10'|         <td>'),
    (Name: 'template 50'; Container: '';
      Input: '<body><template><td></td><colgroup></caption><td></td></template>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <template>'#10'|       content'#10'| ' +
      '        <td>'#10'|         <td>'),
    (Name: 'template 51'; Container: '';
      Input: '<body><template><td></td></table><td></td></template>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <template>'#10'|       content'#10'| ' +
      '        <td>'#10'|         <td>'),
    (Name: 'template 52'; Container: '';
      Input: '<body><template><tr></tr><tbody><tr></tr></template>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <template>'#10'|       content'#10'| ' +
      '        <tr>'#10'|         <tr>'),
    (Name: 'template 53'; Container: '';
      Input: '<body><template><tr></tr><caption><tr></tr></template>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <template>'#10'|       content'#10'| ' +
      '        <tr>'#10'|         <tr>'),
    (Name: 'template 54'; Container: '';
      Input: '<body><template><tr></tr></table><tr></tr></template>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <template>'#10'|       content'#10'| ' +
      '        <tr>'#10'|         <tr>'),
    (Name: 'template 55'; Container: '';
      Input: '<body><template><thead></thead><caption></caption><tbody></tbody></template>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <template>'#10'|       content'#10'| ' +
      '        <thead>'#10'|         <caption>'#10'|         <tbody>'),
    (Name: 'template 56'; Container: '';
      Input: '<body><template><thead></thead></table><tbody></tbody></template></body>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <template>'#10'|       content'#10'| ' +
      '        <thead>'#10'|         <tbody>'),
    (Name: 'template 57'; Container: '';
      Input: '<body><template><div><tr></tr></div></template>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <template>'#10'|       content'#10'| ' +
      '        <div>'),
    (Name: 'template 58'; Container: '';
      Input: '<body><template><em>Hello</em></template>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <template>'#10'|       content'#10'| ' +
      '        <em>'#10'|           "Hello"'),
    (Name: 'template 59'; Container: '';
      Input: '<body><template><!--comment--></template>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <template>'#10'|       content'#10'| ' +
      '        <!-- comment -->'),
    (Name: 'template 60'; Container: '';
      Input: '<body><template><style></style><td></td></template>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <template>'#10'|       content'#10'| ' +
      '        <style>'#10'|         <td>'),
    (Name: 'template 61'; Container: '';
      Input: '<body><template><meta><td></td></template>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <template>'#10'|       content'#10'| ' +
      '        <meta>'#10'|         <td>'),
    (Name: 'template 62'; Container: '';
      Input: '<body><template><link><td></td></template>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <template>'#10'|       content'#10'| ' +
      '        <link>'#10'|         <td>'),
    (Name: 'template 63'; Container: '';
      Input: '<body><table><colgroup><template><col></col></template></colgroup></table></body>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <colgroup>'#10'| ' +
      '        <template>'#10'|           content'#10'|             <col>'),
    (Name: 'template 64'; Container: '';
      Input: '<body a=b><template><div></div><body c=d><div></div></body></template></body>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     a="b"'#10'|     <template>'#10'|     ' +
      '  content'#10'|         <div>'#10'|         <div>'),
    (Name: 'template 65'; Container: '';
      Input: '<html a=b><template><div><html b=c><span></template>';
      Tree: '#document'#10'| <html>'#10'|   a="b"'#10'|   <head>'#10'|     <template>'#10'|       content'#10'|  ' +
      '       <div>'#10'|           <span>'#10'|   <body>'),
    (Name: 'template 66'; Container: '';
      Input: '<html a=b><template><col></col><html b=c><col></col></template>';
      Tree: '#document'#10'| <html>'#10'|   a="b"'#10'|   <head>'#10'|     <template>'#10'|       content'#10'|  ' +
      '       <col>'#10'|         <col>'#10'|   <body>'),
    (Name: 'template 67'; Container: '';
      Input: '<html a=b><template><frame></frame><html b=c><frame></frame></template>';
      Tree: '#document'#10'| <html>'#10'|   a="b"'#10'|   <head>'#10'|     <template>'#10'|       content'#10'|  ' +
      ' <body>'),
    (Name: 'template 68'; Container: '';
      Input: '<body><template><tr></tr><template></template><td></td></template>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <template>'#10'|       content'#10'| ' +
      '        <tr>'#10'|         <template>'#10'|           content'#10'|         <tr>'#10'|           <td' +
      '>'),
    (Name: 'template 69'; Container: '';
      Input: '<body><template><thead></thead><template><tr></tr></template><tr></tr><tfoot></tfoot></template>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <template>'#10'|       content'#10'| ' +
      '        <thead>'#10'|         <template>'#10'|           content'#10'|             <tr>'#10'|       ' +
      '  <tbody>'#10'|           <tr>'#10'|         <tfoot>'),
    (Name: 'template 70'; Container: '';
      Input: '<body><template><template><b><template></template></template>text</template>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <template>'#10'|       content'#10'| ' +
      '        <template>'#10'|           content'#10'|             <b>'#10'|               <template>'#10'|' +
      '                 content'#10'|         "text"'),
    (Name: 'template 71'; Container: '';
      Input: '<body><template><col><colgroup>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <template>'#10'|       content'#10'| ' +
      '        <col>'),
    (Name: 'template 72'; Container: '';
      Input: '<body><template><col></colgroup>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <template>'#10'|       content'#10'| ' +
      '        <col>'),
    (Name: 'template 73'; Container: '';
      Input: '<body><template><col><colgroup></template></body>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <template>'#10'|       content'#10'| ' +
      '        <col>'),
    (Name: 'template 74'; Container: '';
      Input: '<body><template><col><div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <template>'#10'|       content'#10'| ' +
      '        <col>'),
    (Name: 'template 75'; Container: '';
      Input: '<body><template><col></div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <template>'#10'|       content'#10'| ' +
      '        <col>'),
    (Name: 'template 76'; Container: '';
      Input: '<body><template><col>Hello';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <template>'#10'|       content'#10'| ' +
      '        <col>'),
    (Name: 'template 77'; Container: '';
      Input: '<body><template><i><menu>Foo</i>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <template>'#10'|       content'#10'| ' +
      '        <i>'#10'|         <menu>'#10'|           <i>'#10'|             "Foo"'),
    (Name: 'template 78'; Container: '';
      Input: '<body><template></div><div>Foo</div><template></template><tr></tr>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <template>'#10'|       content'#10'| ' +
      '        <div>'#10'|           "Foo"'#10'|         <template>'#10'|           content'),
    (Name: 'template 79'; Container: '';
      Input: '<body><div><template></div><tr><td>Foo</td></tr></template>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       <template>'#10'|   ' +
      '      content'#10'|           <tr>'#10'|             <td>'#10'|               "Foo"'),
    (Name: 'template 80'; Container: '';
      Input: '<template></figcaption><sub><table></table>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <template>'#10'|       content'#10'|         <sub>'#10 +
      '|           <table>'#10'|   <body>'),
    (Name: 'template 81'; Container: '';
      Input: '<template><template>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <template>'#10'|       content'#10'|         <templa' +
      'te>'#10'|           content'#10'|   <body>'),
    (Name: 'template 82'; Container: '';
      Input: '<template><div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <template>'#10'|       content'#10'|         <div>'#10 +
      '|   <body>'),
    (Name: 'template 83'; Container: '';
      Input: '<template><template><div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <template>'#10'|       content'#10'|         <templa' +
      'te>'#10'|           content'#10'|             <div>'#10'|   <body>'),
    (Name: 'template 84'; Container: '';
      Input: '<template><template><table>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <template>'#10'|       content'#10'|         <templa' +
      'te>'#10'|           content'#10'|             <table>'#10'|   <body>'),
    (Name: 'template 85'; Container: '';
      Input: '<template><template><tbody>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <template>'#10'|       content'#10'|         <templa' +
      'te>'#10'|           content'#10'|             <tbody>'#10'|   <body>'),
    (Name: 'template 86'; Container: '';
      Input: '<template><template><tr>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <template>'#10'|       content'#10'|         <templa' +
      'te>'#10'|           content'#10'|             <tr>'#10'|   <body>'),
    (Name: 'template 87'; Container: '';
      Input: '<template><template><td>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <template>'#10'|       content'#10'|         <templa' +
      'te>'#10'|           content'#10'|             <td>'#10'|   <body>'),
    (Name: 'template 88'; Container: '';
      Input: '<template><template><caption>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <template>'#10'|       content'#10'|         <templa' +
      'te>'#10'|           content'#10'|             <caption>'#10'|   <body>'),
    (Name: 'template 89'; Container: '';
      Input: '<template><template><colgroup>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <template>'#10'|       content'#10'|         <templa' +
      'te>'#10'|           content'#10'|             <colgroup>'#10'|   <body>'),
    (Name: 'template 90'; Container: '';
      Input: '<template><template><col>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <template>'#10'|       content'#10'|         <templa' +
      'te>'#10'|           content'#10'|             <col>'#10'|   <body>'),
    (Name: 'template 91'; Container: '';
      Input: '<template><template><tbody><select>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <template>'#10'|       content'#10'|         <templa' +
      'te>'#10'|           content'#10'|             <tbody>'#10'|             <select>'#10'|   <body>'),
    (Name: 'template 92'; Container: '';
      Input: '<template><template><table>Foo';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <template>'#10'|       content'#10'|         <templa' +
      'te>'#10'|           content'#10'|             "Foo"'#10'|             <table>'#10'|   <body>'),
    (Name: 'template 93'; Container: '';
      Input: '<template><template><frame>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <template>'#10'|       content'#10'|         <templa' +
      'te>'#10'|           content'#10'|   <body>'),
    (Name: 'template 94'; Container: '';
      Input: '<template><template><script>var i';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <template>'#10'|       content'#10'|         <templa' +
      'te>'#10'|           content'#10'|             <script>'#10'|               "var i"'#10'|   <body>'),
    (Name: 'template 95'; Container: '';
      Input: '<template><template><style>var i';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <template>'#10'|       content'#10'|         <templa' +
      'te>'#10'|           content'#10'|             <style>'#10'|               "var i"'#10'|   <body>'),
    (Name: 'template 96'; Container: '';
      Input: '<template><table></template><body><span>Foo';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <template>'#10'|       content'#10'|         <table>' +
      #10'|   <body>'#10'|     <span>'#10'|       "Foo"'),
    (Name: 'template 97'; Container: '';
      Input: '<template><td></template><body><span>Foo';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <template>'#10'|       content'#10'|         <td>'#10 +
      '|   <body>'#10'|     <span>'#10'|       "Foo"'),
    (Name: 'template 98'; Container: '';
      Input: '<template><object></template><body><span>Foo';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <template>'#10'|       content'#10'|         <object' +
      '>'#10'|   <body>'#10'|     <span>'#10'|       "Foo"'),
    (Name: 'template 99'; Container: '';
      Input: '<template><svg><template>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <template>'#10'|       content'#10'|         <svg sv' +
      'g>'#10'|           <svg template>'#10'|   <body>'),
    (Name: 'template 100'; Container: '';
      Input: '<template><svg><foo><template><foreignObject><div></template><div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <template>'#10'|       content'#10'|         <svg sv' +
      'g>'#10'|           <svg foo>'#10'|             <svg template>'#10'|               <svg foreignObject' +
      '>'#10'|                 <div>'#10'|   <body>'#10'|     <div>'),
    (Name: 'template 101'; Container: '';
      Input: '<dummy><template><span></dummy>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <dummy>'#10'|       <template>'#10'| ' +
      '        content'#10'|           <span>'),
    (Name: 'template 102'; Container: '';
      Input: '<body><table><tr><td><select><template>Foo</template><caption>A</table>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <tbody>'#10'|    ' +
      '     <tr>'#10'|           <td>'#10'|             <select>'#10'|               <template>'#10'|      ' +
      '           content'#10'|                   "Foo"'#10'|       <caption>'#10'|         "A"'),
    (Name: 'template 103'; Container: '';
      Input: '<body></body><template>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <template>'#10'|       content'),
    (Name: 'template 104'; Container: '';
      Input: '<head></head><template>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <template>'#10'|       content'#10'|   <body>'),
    (Name: 'template 105'; Container: '';
      Input: '<head></head><template>Foo</template>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <template>'#10'|       content'#10'|         "Foo"'#10 +
      '|   <body>'),
    (Name: 'template 106'; Container: '';
      Input: '<html><head></head><template></template><head>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <template>'#10'|       content'#10'|   <body>'),
    (Name: 'template 107'; Container: '';
      Input: '<!DOCTYPE HTML><dummy><table><template><table><template><table><script>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <dummy>'#10'|  ' +
      '     <table>'#10'|         <template>'#10'|           content'#10'|             <table>'#10'|       ' +
      '        <template>'#10'|                 content'#10'|                   <table>'#10'|              ' +
      '       <script>'),
    (Name: 'template 108'; Container: '';
      Input: '<template><a><table><a>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <template>'#10'|       content'#10'|         <a>'#10 +
      '|           <a>'#10'|           <table>'#10'|   <body>'),
    (Name: 'template 109'; Container: '';
      Input: '<!DOCTYPE HTML><template><tr><td>cell</td></tr></template>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <template>'#10'|       content' +
      #10'|         <tr>'#10'|           <td>'#10'|             "cell"'#10'|   <body>'),
    (Name: 'template 110'; Container: '';
      Input: '<!DOCTYPE HTML><template> <tr> <td>cell</td> </tr> </template>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <template>'#10'|       content' +
      #10'|         " "'#10'|         <tr>'#10'|           " "'#10'|           <td>'#10'|             "cell' +
      '"'#10'|           " "'#10'|         " "'#10'|   <body>'),
    (Name: 'template 111'; Container: '';
      Input: '<!DOCTYPE HTML><template><tr><td>cell</td></tr>a</template>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <template>'#10'|       content' +
      #10'|         <tr>'#10'|           <td>'#10'|             "cell"'#10'|         "a"'#10'|   <body>'),
    (Name: 'tests1 1'; Container: '';
      Input: 'Test';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "Test"'),
    (Name: 'tests1 2'; Container: '';
      Input: '<p>One<p>Two';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|       "One"'#10'|     <p>'#10 +
      '|       "Two"'),
    (Name: 'tests1 3'; Container: '';
      Input: 'Line1<br>Line2<br>Line3<br>Line4';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "Line1"'#10'|     <br>'#10'|     "Lin' +
      'e2"'#10'|     <br>'#10'|     "Line3"'#10'|     <br>'#10'|     "Line4"'),
    (Name: 'tests1 4'; Container: '';
      Input: '<html>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'tests1 5'; Container: '';
      Input: '<head>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'tests1 6'; Container: '';
      Input: '<body>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'tests1 7'; Container: '';
      Input: '<html><head>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'tests1 8'; Container: '';
      Input: '<html><head></head>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'tests1 9'; Container: '';
      Input: '<html><head></head><body>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'tests1 10'; Container: '';
      Input: '<html><head></head><body></body>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'tests1 11'; Container: '';
      Input: '<html><head><body></body></html>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'tests1 12'; Container: '';
      Input: '<html><head></body></html>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'tests1 13'; Container: '';
      Input: '<html><head><body></html>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'tests1 14'; Container: '';
      Input: '<html><body></html>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'tests1 15'; Container: '';
      Input: '<body></html>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'tests1 16'; Container: '';
      Input: '<head></html>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'tests1 17'; Container: '';
      Input: '</head>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'tests1 18'; Container: '';
      Input: '</body>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'tests1 19'; Container: '';
      Input: '</html>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'tests1 20'; Container: '';
      Input: '<b><table><td><i></table>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <b>'#10'|       <table>'#10'|        ' +
      ' <tbody>'#10'|           <tr>'#10'|             <td>'#10'|               <i>'),
    (Name: 'tests1 21'; Container: '';
      Input: '<b><table><td></b><i></table>X';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <b>'#10'|       <table>'#10'|        ' +
      ' <tbody>'#10'|           <tr>'#10'|             <td>'#10'|               <i>'#10'|       "X"'),
    (Name: 'tests1 22'; Container: '';
      Input: '<h1>Hello<h2>World';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <h1>'#10'|       "Hello"'#10'|     <h' +
      '2>'#10'|       "World"'),
    (Name: 'tests1 23'; Container: '';
      Input: '<a><p>X<a>Y</a>Z</p></a>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <a>'#10'|     <p>'#10'|       <a>'#10 +
      '|         "X"'#10'|       <a>'#10'|         "Y"'#10'|       "Z"'),
    (Name: 'tests1 24'; Container: '';
      Input: '<b><button>foo</b>bar';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <b>'#10'|     <button>'#10'|       <b' +
      '>'#10'|         "foo"'#10'|       "bar"'),
    (Name: 'tests1 25'; Container: '';
      Input: '<!DOCTYPE html><span><button>foo</span>bar';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <span>'#10'|   ' +
      '    <button>'#10'|         "foobar"'),
    (Name: 'tests1 26'; Container: '';
      Input: '<p><b><div><marquee></p></b></div>X';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|       <b>'#10'|     <div>'#10 +
      '|       <b>'#10'|         <marquee>'#10'|           <p>'#10'|           "X"'),
    (Name: 'tests1 27'; Container: '';
      Input: '<script><div></script></div><title><p></title><p><p>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<div>"'#10'|     <title>'#10'|' +
      '       "<p>"'#10'|   <body>'#10'|     <p>'#10'|     <p>'),
    (Name: 'tests1 28'; Container: '';
      Input: '<!--><div>--<!-->';
      Tree: '#document'#10'| <!--  -->'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       "--' +
      '"'#10'|       <!--  -->'),
    (Name: 'tests1 29'; Container: '';
      Input: '<p><hr></p>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|     <hr>'#10'|     <p>'),
    (Name: 'tests1 30'; Container: '';
      Input: '<select><b><option><select><option></b></select>X';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'#10'|       <b>'#10'|       ' +
      '  <option>'#10'|     <b>'#10'|       <option>'#10'|     "X"'),
    (Name: 'tests1 31'; Container: '';
      Input: '<a><table><td><a><table></table><a></tr><a></table><b>X</b>C<a>Y';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <a>'#10'|       <a>'#10'|       <tabl' +
      'e>'#10'|         <tbody>'#10'|           <tr>'#10'|             <td>'#10'|               <a>'#10'|  ' +
      '               <table>'#10'|               <a>'#10'|     <a>'#10'|       <b>'#10'|         "X"'#10'|' +
      '       "C"'#10'|     <a>'#10'|       "Y"'),
    (Name: 'tests1 32'; Container: '';
      Input: '<a X>0<b>1<a Y>2';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <a>'#10'|       x=""'#10'|       "0"'#10 +
      '|       <b>'#10'|         "1"'#10'|     <b>'#10'|       <a>'#10'|         y=""'#10'|         "2"'),
    (Name: 'tests1 33'; Container: '';
      Input: '<!-----><font><div>hello<table>excite!<b>me!<th><i>please!</tr><!--X-->';
      Tree: '#document'#10'| <!-- - -->'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <font>'#10'|       <' +
      'div>'#10'|         "helloexcite!"'#10'|         <b>'#10'|           "me!"'#10'|         <table>'#10'|' +
      '           <tbody>'#10'|             <tr>'#10'|               <th>'#10'|                 <i>'#10'|  ' +
      '                 "please!"'#10'|             <!-- X -->'),
    (Name: 'tests1 34'; Container: '';
      Input: '<!DOCTYPE html><li>hello<li>world<ul>how<li>do</ul>you</body><!--do-->';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <li>'#10'|     ' +
      '  "hello"'#10'|     <li>'#10'|       "world"'#10'|       <ul>'#10'|         "how"'#10'|         <li>' +
      #10'|           "do"'#10'|       "you"'#10'|   <!-- do -->'),
    (Name: 'tests1 35'; Container: '';
      Input: '<!DOCTYPE html>A<option>B<optgroup>C<select>D</option>E';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "A"'#10'|     <' +
      'option>'#10'|       "B"'#10'|     <optgroup>'#10'|       "C"'#10'|       <select>'#10'|         "DE"'),
    (Name: 'tests1 36'; Container: '';
      Input: '<';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "<"'),
    (Name: 'tests1 37'; Container: '';
      Input: '<#';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "<#"'),
    (Name: 'tests1 38'; Container: '';
      Input: '</';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "</"'),
    (Name: 'tests1 39'; Container: '';
      Input: '</#';
      Tree: '#document'#10'| <!-- # -->'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'tests1 40'; Container: '';
      Input: '<?';
      Tree: '#document'#10'| <!-- ? -->'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'tests1 41'; Container: '';
      Input: '<?#';
      Tree: '#document'#10'| <!-- ?# -->'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'tests1 42'; Container: '';
      Input: '<!';
      Tree: '#document'#10'| <!--  -->'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'tests1 43'; Container: '';
      Input: '<!#';
      Tree: '#document'#10'| <!-- # -->'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'tests1 44'; Container: '';
      Input: '<?COMMENT?>';
      Tree: '#document'#10'| <!-- ?COMMENT? -->'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'tests1 45'; Container: '';
      Input: '<!COMMENT>';
      Tree: '#document'#10'| <!-- COMMENT -->'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'tests1 46'; Container: '';
      Input: '</ COMMENT >';
      Tree: '#document'#10'| <!--  COMMENT  -->'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'tests1 47'; Container: '';
      Input: '<?COM--MENT?>';
      Tree: '#document'#10'| <!-- ?COM--MENT? -->'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'tests1 48'; Container: '';
      Input: '<!COM--MENT>';
      Tree: '#document'#10'| <!-- COM--MENT -->'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'tests1 49'; Container: '';
      Input: '</ COM--MENT >';
      Tree: '#document'#10'| <!--  COM--MENT  -->'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'tests1 50'; Container: '';
      Input: '<!DOCTYPE html><style> EOF';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <style>'#10'|       " EOF"'#10 +
      '|   <body>'),
    (Name: 'tests1 51'; Container: '';
      Input: '<!DOCTYPE html><script> <!-- </script> --> </script> EOF';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       " <!-- "'#10 +
      '|     " "'#10'|   <body>'#10'|     "-->  EOF"'),
    (Name: 'tests1 52'; Container: '';
      Input: '<b><p></b>TEST';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <b>'#10'|     <p>'#10'|       <b>'#10 +
      '|       "TEST"'),
    (Name: 'tests1 53'; Container: '';
      Input: '<p id=a><b><p id=b></b>TEST';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|       id="a"'#10'|       <b' +
      '>'#10'|     <p>'#10'|       id="b"'#10'|       "TEST"'),
    (Name: 'tests1 54'; Container: '';
      Input: '<b id=a><p><b id=b></p></b>TEST';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <b>'#10'|       id="a"'#10'|       <p' +
      '>'#10'|         <b>'#10'|           id="b"'#10'|       "TEST"'),
    (Name: 'tests1 55'; Container: '';
      Input: '<!DOCTYPE html><title>U-test</title><body><div><p>Test<u></p></div></body>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <title>'#10'|       "U-test"'#10 +
      '|   <body>'#10'|     <div>'#10'|       <p>'#10'|         "Test"'#10'|         <u>'),
    (Name: 'tests1 56'; Container: '';
      Input: '<!DOCTYPE html><font><table></font></table></font>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <font>'#10'|   ' +
      '    <table>'),
    (Name: 'tests1 57'; Container: '';
      Input: '<font><p>hello<b>cruel</font>world';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <font>'#10'|     <p>'#10'|       <fon' +
      't>'#10'|         "hello"'#10'|         <b>'#10'|           "cruel"'#10'|       <b>'#10'|         "wo' +
      'rld"'),
    (Name: 'tests1 58'; Container: '';
      Input: '<b>Test</i>Test';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <b>'#10'|       "TestTest"'),
    (Name: 'tests1 59'; Container: '';
      Input: '<b>A<cite>B<div>C';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <b>'#10'|       "A"'#10'|       <cite' +
      '>'#10'|         "B"'#10'|         <div>'#10'|           "C"'),
    (Name: 'tests1 60'; Container: '';
      Input: '<b>A<cite>B<div>C</cite>D';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <b>'#10'|       "A"'#10'|       <cite' +
      '>'#10'|         "B"'#10'|         <div>'#10'|           "CD"'),
    (Name: 'tests1 61'; Container: '';
      Input: '<b>A<cite>B<div>C</b>D';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <b>'#10'|       "A"'#10'|       <cite' +
      '>'#10'|         "B"'#10'|     <div>'#10'|       <b>'#10'|         "C"'#10'|       "D"'),
    (Name: 'tests1 62'; Container: '';
      Input: '';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'tests1 63'; Container: '';
      Input: '<DIV>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'),
    (Name: 'tests1 64'; Container: '';
      Input: '<DIV> abc';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       " abc"'),
    (Name: 'tests1 65'; Container: '';
      Input: '<DIV> abc <B>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       " abc "'#10'|      ' +
      ' <b>'),
    (Name: 'tests1 66'; Container: '';
      Input: '<DIV> abc <B> def';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       " abc "'#10'|      ' +
      ' <b>'#10'|         " def"'),
    (Name: 'tests1 67'; Container: '';
      Input: '<DIV> abc <B> def <I>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       " abc "'#10'|      ' +
      ' <b>'#10'|         " def "'#10'|         <i>'),
    (Name: 'tests1 68'; Container: '';
      Input: '<DIV> abc <B> def <I> ghi';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       " abc "'#10'|      ' +
      ' <b>'#10'|         " def "'#10'|         <i>'#10'|           " ghi"'),
    (Name: 'tests1 69'; Container: '';
      Input: '<DIV> abc <B> def <I> ghi <P>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       " abc "'#10'|      ' +
      ' <b>'#10'|         " def "'#10'|         <i>'#10'|           " ghi "'#10'|           <p>'),
    (Name: 'tests1 70'; Container: '';
      Input: '<DIV> abc <B> def <I> ghi <P> jkl';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       " abc "'#10'|      ' +
      ' <b>'#10'|         " def "'#10'|         <i>'#10'|           " ghi "'#10'|           <p>'#10'|      ' +
      '       " jkl"'),
    (Name: 'tests1 71'; Container: '';
      Input: '<DIV> abc <B> def <I> ghi <P> jkl </B>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       " abc "'#10'|      ' +
      ' <b>'#10'|         " def "'#10'|         <i>'#10'|           " ghi "'#10'|       <i>'#10'|         <' +
      'p>'#10'|           <b>'#10'|             " jkl "'),
    (Name: 'tests1 72'; Container: '';
      Input: '<DIV> abc <B> def <I> ghi <P> jkl </B> mno';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       " abc "'#10'|      ' +
      ' <b>'#10'|         " def "'#10'|         <i>'#10'|           " ghi "'#10'|       <i>'#10'|         <' +
      'p>'#10'|           <b>'#10'|             " jkl "'#10'|           " mno"'),
    (Name: 'tests1 73'; Container: '';
      Input: '<DIV> abc <B> def <I> ghi <P> jkl </B> mno </I>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       " abc "'#10'|      ' +
      ' <b>'#10'|         " def "'#10'|         <i>'#10'|           " ghi "'#10'|       <i>'#10'|       <p>' +
      #10'|         <i>'#10'|           <b>'#10'|             " jkl "'#10'|           " mno "'),
    (Name: 'tests1 74'; Container: '';
      Input: '<DIV> abc <B> def <I> ghi <P> jkl </B> mno </I> pqr';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       " abc "'#10'|      ' +
      ' <b>'#10'|         " def "'#10'|         <i>'#10'|           " ghi "'#10'|       <i>'#10'|       <p>' +
      #10'|         <i>'#10'|           <b>'#10'|             " jkl "'#10'|           " mno "'#10'|        ' +
      ' " pqr"'),
    (Name: 'tests1 75'; Container: '';
      Input: '<DIV> abc <B> def <I> ghi <P> jkl </B> mno </I> pqr </P>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       " abc "'#10'|      ' +
      ' <b>'#10'|         " def "'#10'|         <i>'#10'|           " ghi "'#10'|       <i>'#10'|       <p>' +
      #10'|         <i>'#10'|           <b>'#10'|             " jkl "'#10'|           " mno "'#10'|        ' +
      ' " pqr "'),
    (Name: 'tests1 76'; Container: '';
      Input: '<DIV> abc <B> def <I> ghi <P> jkl </B> mno </I> pqr </P> stu';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       " abc "'#10'|      ' +
      ' <b>'#10'|         " def "'#10'|         <i>'#10'|           " ghi "'#10'|       <i>'#10'|       <p>' +
      #10'|         <i>'#10'|           <b>'#10'|             " jkl "'#10'|           " mno "'#10'|        ' +
      ' " pqr "'#10'|       " stu"'),
    (Name: 'tests1 77'; Container: '';
      Input: '<test attribute-------------------------------------------------------------------------------------' +
      '----------------------------------------------------------------------------------------------------' +
      '----------------------------------------------------------------------------------------------------' +
      '----------------------------------------------------------------------------------------------------' +
      '----------------------------------------------------------------------------------------------------' +
      '----------------------------------------------------------------------------------------------------' +
      '----------------------------------------------------------------------------------------------------' +
      '----------------------------------------------------------------------------------------------------' +
      '----------------------------------------------------------------------------------------------------' +
      '----------------------------------------------------------------------------------------------------' +
      '--------------------------------------->';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <test>'#10'|       attribute---------' +
      '----------------------------------------------------------------------------------------------------' +
      '----------------------------------------------------------------------------------------------------' +
      '----------------------------------------------------------------------------------------------------' +
      '----------------------------------------------------------------------------------------------------' +
      '----------------------------------------------------------------------------------------------------' +
      '----------------------------------------------------------------------------------------------------' +
      '----------------------------------------------------------------------------------------------------' +
      '----------------------------------------------------------------------------------------------------' +
      '----------------------------------------------------------------------------------------------------' +
      '----------------------------------------------------------------------------------------------------' +
      '---------------=""'),
    (Name: 'tests1 78'; Container: '';
      Input: '<a href="blah">aba<table><a href="foo">br<tr><td></td></tr>x</table>aoe';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <a>'#10'|       href="blah"'#10'|    ' +
      '   "aba"'#10'|       <a>'#10'|         href="foo"'#10'|         "br"'#10'|       <a>'#10'|         h' +
      'ref="foo"'#10'|         "x"'#10'|       <table>'#10'|         <tbody>'#10'|           <tr>'#10'|    ' +
      '         <td>'#10'|     <a>'#10'|       href="foo"'#10'|       "aoe"'),
    (Name: 'tests1 79'; Container: '';
      Input: '<a href="blah">aba<table><tr><td><a href="foo">br</td></tr>x</table>aoe';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <a>'#10'|       href="blah"'#10'|    ' +
      '   "abax"'#10'|       <table>'#10'|         <tbody>'#10'|           <tr>'#10'|             <td>'#10'|' +
      '               <a>'#10'|                 href="foo"'#10'|                 "br"'#10'|       "aoe"'),
    (Name: 'tests1 80'; Container: '';
      Input: '<table><a href="blah">aba<tr><td><a href="foo">br</td></tr>x</table>aoe';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <a>'#10'|       href="blah"'#10'|    ' +
      '   "aba"'#10'|     <a>'#10'|       href="blah"'#10'|       "x"'#10'|     <table>'#10'|       <tbody>' +
      #10'|         <tr>'#10'|           <td>'#10'|             <a>'#10'|               href="foo"'#10'|   ' +
      '            "br"'#10'|     <a>'#10'|       href="blah"'#10'|       "aoe"'),
    (Name: 'tests1 81'; Container: '';
      Input: '<a href=a>aa<marquee>aa<a href=b>bb</marquee>aa';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <a>'#10'|       href="a"'#10'|       ' +
      '"aa"'#10'|       <marquee>'#10'|         "aa"'#10'|         <a>'#10'|           href="b"'#10'|      ' +
      '     "bb"'#10'|       "aa"'),
    (Name: 'tests1 82'; Container: '';
      Input: '<wbr><strike><code></strike><code><strike></code>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <wbr>'#10'|     <strike>'#10'|       ' +
      '<code>'#10'|     <code>'#10'|       <code>'#10'|         <strike>'),
    (Name: 'tests1 83'; Container: '';
      Input: '<!DOCTYPE html><spacer>foo';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <spacer>'#10'| ' +
      '      "foo"'),
    (Name: 'tests1 84'; Container: '';
      Input: '<title><meta></title><link><title><meta></title>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <title>'#10'|       "<meta>"'#10'|     <link>'#10'| ' +
      '    <title>'#10'|       "<meta>"'#10'|   <body>'),
    (Name: 'tests1 85'; Container: '';
      Input: '<style><!--</style><meta><script>--><link></script>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <style>'#10'|       "<!--"'#10'|     <meta>'#10'|   ' +
      '  <script>'#10'|       "--><link>"'#10'|   <body>'),
    (Name: 'tests1 86'; Container: '';
      Input: '<head><meta></head><link>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <meta>'#10'|     <link>'#10'|   <body>'),
    (Name: 'tests1 87'; Container: '';
      Input: '<table><tr><tr><td><td><span><th><span>X</table>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <tbody>'#10'|    ' +
      '     <tr>'#10'|         <tr>'#10'|           <td>'#10'|           <td>'#10'|             <span>'#10'|' +
      '           <th>'#10'|             <span>'#10'|               "X"'),
    (Name: 'tests1 88'; Container: '';
      Input: '<body><body><base><link><meta><title><p></title><body><p></body>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <base>'#10'|     <link>'#10'|     <me' +
      'ta>'#10'|     <title>'#10'|       "<p>"'#10'|     <p>'),
    (Name: 'tests1 89'; Container: '';
      Input: '<textarea><p></textarea>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <textarea>'#10'|       "<p>"'),
    (Name: 'tests1 90'; Container: '';
      Input: '<p><image></p>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|       <img>'),
    (Name: 'tests1 91'; Container: '';
      Input: '<a><table><a></table><p><a><div><a>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <a>'#10'|       <a>'#10'|       <tabl' +
      'e>'#10'|     <p>'#10'|       <a>'#10'|     <div>'#10'|       <a>'),
    (Name: 'tests1 92'; Container: '';
      Input: '<head></p><meta><p>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <meta>'#10'|   <body>'#10'|     <p>'),
    (Name: 'tests1 93'; Container: '';
      Input: '<head></html><meta><p>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <meta>'#10'|     <p>'),
    (Name: 'tests1 94'; Container: '';
      Input: '<b><table><td></b><i></table>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <b>'#10'|       <table>'#10'|        ' +
      ' <tbody>'#10'|           <tr>'#10'|             <td>'#10'|               <i>'),
    (Name: 'tests1 95'; Container: '';
      Input: '<h1><h2>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <h1>'#10'|     <h2>'),
    (Name: 'tests1 96'; Container: '';
      Input: '<a><p><a></a></p></a>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <a>'#10'|     <p>'#10'|       <a>'#10 +
      '|       <a>'),
    (Name: 'tests1 97'; Container: '';
      Input: '<b><button></b></button></b>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <b>'#10'|     <button>'#10'|       <b' +
      '>'),
    (Name: 'tests1 98'; Container: '';
      Input: '<p><b><div><marquee></p></b></div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|       <b>'#10'|     <div>'#10 +
      '|       <b>'#10'|         <marquee>'#10'|           <p>'),
    (Name: 'tests1 99'; Container: '';
      Input: '<script></script></div><title></title><p><p>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|     <title>'#10'|   <body>'#10'|     ' +
      '<p>'#10'|     <p>'),
    (Name: 'tests1 100'; Container: '';
      Input: '<select><b><option><select><option></b></select>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'#10'|       <b>'#10'|       ' +
      '  <option>'#10'|     <b>'#10'|       <option>'),
    (Name: 'tests1 101'; Container: '';
      Input: '<html><head><title></title><body></body></html>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <title>'#10'|   <body>'),
    (Name: 'tests1 102'; Container: '';
      Input: '<a><table><td><a><table></table><a></tr><a></table><a>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <a>'#10'|       <a>'#10'|       <tabl' +
      'e>'#10'|         <tbody>'#10'|           <tr>'#10'|             <td>'#10'|               <a>'#10'|  ' +
      '               <table>'#10'|               <a>'#10'|     <a>'),
    (Name: 'tests1 103'; Container: '';
      Input: '<ul><li></li><div><li></div><li><li><div><li><address><li><b><em></b><li></ul>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <ul>'#10'|       <li>'#10'|       <di' +
      'v>'#10'|         <li>'#10'|       <li>'#10'|       <li>'#10'|         <div>'#10'|       <li>'#10'|  ' +
      '       <address>'#10'|       <li>'#10'|         <b>'#10'|           <em>'#10'|       <li>'),
    (Name: 'tests1 104'; Container: '';
      Input: '<ul><li><ul></li><li>a</li></ul></li></ul>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <ul>'#10'|       <li>'#10'|         <' +
      'ul>'#10'|           <li>'#10'|             "a"'),
    (Name: 'tests1 105'; Container: '';
      Input: '<frameset><frame><frameset><frame></frameset><noframes></noframes></frameset>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <frameset>'#10'|     <frame>'#10'|     <frameset>'#10'|' +
      '       <frame>'#10'|     <noframes>'),
    (Name: 'tests1 106'; Container: '';
      Input: '<h1><table><td><h3></table><h3></h1>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <h1>'#10'|       <table>'#10'|       ' +
      '  <tbody>'#10'|           <tr>'#10'|             <td>'#10'|               <h3>'#10'|     <h3>'),
    (Name: 'tests1 107'; Container: '';
      Input: '<table><colgroup><col><colgroup><col><col><col><colgroup><col><col><thead><tr><td></table>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <colgroup>'#10'| ' +
      '        <col>'#10'|       <colgroup>'#10'|         <col>'#10'|         <col>'#10'|         <col>'#10 +
      '|       <colgroup>'#10'|         <col>'#10'|         <col>'#10'|       <thead>'#10'|         <tr>'#10 +
      '|           <td>'),
    (Name: 'tests1 108'; Container: '';
      Input: '<table><col><tbody><col><tr><col><td><col></table><col>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <colgroup>'#10'| ' +
      '        <col>'#10'|       <tbody>'#10'|       <colgroup>'#10'|         <col>'#10'|       <tbody>'#10 +
      '|         <tr>'#10'|       <colgroup>'#10'|         <col>'#10'|       <tbody>'#10'|         <tr>'#10 +
      '|           <td>'#10'|       <colgroup>'#10'|         <col>'),
    (Name: 'tests1 109'; Container: '';
      Input: '<table><colgroup><tbody><colgroup><tr><colgroup><td><colgroup></table><colgroup>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <colgroup>'#10'| ' +
      '      <tbody>'#10'|       <colgroup>'#10'|       <tbody>'#10'|         <tr>'#10'|       <colgroup>'#10 +
      '|       <tbody>'#10'|         <tr>'#10'|           <td>'#10'|       <colgroup>'),
    (Name: 'tests1 110'; Container: '';
      Input: '</strong></b></em></i></u></strike></s></blink></tt></pre></big></small></font></select></h1></h2></' +
      'h3></h4></h5></h6></body></br></a></img></title></span></style></script></table></th></td></tr></fra' +
      'me></area></link></param></hr></input></col></base></meta></basefont></bgsound></embed></spacer></p>' +
      '</dd></dt></caption></colgroup></tbody></tfoot></thead></address></blockquote></center></dir></div><' +
      '/dl></fieldset></listing></menu></ol></ul></li></nobr></wbr></form></button></marquee></object></htm' +
      'l></frameset></head></iframe></image></isindex></noembed></noframes></noscript></optgroup></option><' +
      '/plaintext></textarea>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <br>'#10'|     <p>'),
    (Name: 'tests1 111'; Container: '';
      Input: '<table><tr></strong></b></em></i></u></strike></s></blink></tt></pre></big></small></font></select><' +
      '/h1></h2></h3></h4></h5></h6></body></br></a></img></title></span></style></script></table></th></td' +
      '></tr></frame></area></link></param></hr></input></col></base></meta></basefont></bgsound></embed></' +
      'spacer></p></dd></dt></caption></colgroup></tbody></tfoot></thead></address></blockquote></center></' +
      'dir></div></dl></fieldset></listing></menu></ol></ul></li></nobr></wbr></form></button></marquee></o' +
      'bject></html></frameset></head></iframe></image></isindex></noembed></noframes></noscript></optgroup' +
      '></option></plaintext></textarea>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <br>'#10'|     <table>'#10'|       <t' +
      'body>'#10'|         <tr>'#10'|     <p>'),
    (Name: 'tests1 112'; Container: '';
      Input: '<frameset>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <frameset>'),
    (Name: 'tests10 1'; Container: '';
      Input: '<!DOCTYPE html><svg></svg>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'),
    (Name: 'tests10 2'; Container: '';
      Input: '<!DOCTYPE html><svg></svg><![CDATA[a]]>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|' +
      '     <!-- [CDATA[a]] -->'),
    (Name: 'tests10 3'; Container: '';
      Input: '<!DOCTYPE html><body><svg></svg>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'),
    (Name: 'tests10 4'; Container: '';
      Input: '<!DOCTYPE html><body><select><svg></svg></select>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'#10'| ' +
      '      <svg svg>'),
    (Name: 'tests10 5'; Container: '';
      Input: '<!DOCTYPE html><body><select><option><svg></svg></option></select>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'#10'| ' +
      '      <option>'#10'|         <svg svg>'),
    (Name: 'tests10 6'; Container: '';
      Input: '<!DOCTYPE html><body><table><svg></svg></table>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|' +
      '     <table>'),
    (Name: 'tests10 7'; Container: '';
      Input: '<!DOCTYPE html><body><table><svg><g>foo</g></svg></table>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|' +
      '       <svg g>'#10'|         "foo"'#10'|     <table>'),
    (Name: 'tests10 8'; Container: '';
      Input: '<!DOCTYPE html><body><table><svg><g>foo</g><g>bar</g></svg></table>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|' +
      '       <svg g>'#10'|         "foo"'#10'|       <svg g>'#10'|         "bar"'#10'|     <table>'),
    (Name: 'tests10 9'; Container: '';
      Input: '<!DOCTYPE html><body><table><tbody><svg><g>foo</g><g>bar</g></svg></tbody></table>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|' +
      '       <svg g>'#10'|         "foo"'#10'|       <svg g>'#10'|         "bar"'#10'|     <table>'#10'|  ' +
      '     <tbody>'),
    (Name: 'tests10 10'; Container: '';
      Input: '<!DOCTYPE html><body><table><tbody><tr><svg><g>foo</g><g>bar</g></svg></tr></tbody></table>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|' +
      '       <svg g>'#10'|         "foo"'#10'|       <svg g>'#10'|         "bar"'#10'|     <table>'#10'|  ' +
      '     <tbody>'#10'|         <tr>'),
    (Name: 'tests10 11'; Container: '';
      Input: '<!DOCTYPE html><body><table><tbody><tr><td><svg><g>foo</g><g>bar</g></svg></td></tr></tbody></table>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|  ' +
      '     <tbody>'#10'|         <tr>'#10'|           <td>'#10'|             <svg svg>'#10'|              ' +
      ' <svg g>'#10'|                 "foo"'#10'|               <svg g>'#10'|                 "bar"'),
    (Name: 'tests10 12'; Container: '';
      Input: '<!DOCTYPE html><body><table><tbody><tr><td><svg><g>foo</g><g>bar</g></svg><p>baz</td></tr></tbody></' +
      'table>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|  ' +
      '     <tbody>'#10'|         <tr>'#10'|           <td>'#10'|             <svg svg>'#10'|              ' +
      ' <svg g>'#10'|                 "foo"'#10'|               <svg g>'#10'|                 "bar"'#10'|  ' +
      '           <p>'#10'|               "baz"'),
    (Name: 'tests10 13'; Container: '';
      Input: '<!DOCTYPE html><body><table><caption><svg><g>foo</g><g>bar</g></svg><p>baz</caption></table>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|  ' +
      '     <caption>'#10'|         <svg svg>'#10'|           <svg g>'#10'|             "foo"'#10'|        ' +
      '   <svg g>'#10'|             "bar"'#10'|         <p>'#10'|           "baz"'),
    (Name: 'tests10 14'; Container: '';
      Input: '<!DOCTYPE html><body><table><caption><svg><g>foo</g><g>bar</g><p>baz</table><p>quux';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|  ' +
      '     <caption>'#10'|         <svg svg>'#10'|           <svg g>'#10'|             "foo"'#10'|        ' +
      '   <svg g>'#10'|             "bar"'#10'|         <p>'#10'|           "baz"'#10'|     <p>'#10'|      ' +
      ' "quux"'),
    (Name: 'tests10 15'; Container: '';
      Input: '<!DOCTYPE html><body><table><caption><svg><g>foo</g><g>bar</g>baz</table><p>quux';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|  ' +
      '     <caption>'#10'|         <svg svg>'#10'|           <svg g>'#10'|             "foo"'#10'|        ' +
      '   <svg g>'#10'|             "bar"'#10'|           "baz"'#10'|     <p>'#10'|       "quux"'),
    (Name: 'tests10 16'; Container: '';
      Input: '<!DOCTYPE html><body><table><colgroup><svg><g>foo</g><g>bar</g><p>baz</table><p>quux';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|' +
      '       <svg g>'#10'|         "foo"'#10'|       <svg g>'#10'|         "bar"'#10'|     <p>'#10'|      ' +
      ' "baz"'#10'|     <table>'#10'|       <colgroup>'#10'|     <p>'#10'|       "quux"'),
    (Name: 'tests10 17'; Container: '';
      Input: '<!DOCTYPE html><body><table><tr><td><select><svg><g>foo</g><g>bar</g><p>baz</table><p>quux';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|  ' +
      '     <tbody>'#10'|         <tr>'#10'|           <td>'#10'|             <select>'#10'|               ' +
      '<svg svg>'#10'|                 <svg g>'#10'|                   "foo"'#10'|                 <svg g>'#10 +
      '|                   "bar"'#10'|               <p>'#10'|                 "baz"'#10'|     <p>'#10'|   ' +
      '    "quux"'),
    (Name: 'tests10 18'; Container: '';
      Input: '<!DOCTYPE html><body><table><select><svg><g>foo</g><g>bar</g><p>baz</table><p>quux';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'#10'| ' +
      '      <svg svg>'#10'|         <svg g>'#10'|           "foo"'#10'|         <svg g>'#10'|           "b' +
      'ar"'#10'|       <p>'#10'|         "baz"'#10'|     <table>'#10'|     <p>'#10'|       "quux"'),
    (Name: 'tests10 19'; Container: '';
      Input: '<!DOCTYPE html><body></body></html><svg><g>foo</g><g>bar</g><p>baz';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|' +
      '       <svg g>'#10'|         "foo"'#10'|       <svg g>'#10'|         "bar"'#10'|     <p>'#10'|      ' +
      ' "baz"'),
    (Name: 'tests10 20'; Container: '';
      Input: '<!DOCTYPE html><body></body><svg><g>foo</g><g>bar</g><p>baz';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|' +
      '       <svg g>'#10'|         "foo"'#10'|       <svg g>'#10'|         "bar"'#10'|     <p>'#10'|      ' +
      ' "baz"'),
    (Name: 'tests10 21'; Container: '';
      Input: '<!DOCTYPE html><frameset><svg><g></g><g></g><p><span>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <frameset>'),
    (Name: 'tests10 22'; Container: '';
      Input: '<!DOCTYPE html><frameset></frameset><svg><g></g><g></g><p><span>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <frameset>'),
    (Name: 'tests10 23'; Container: '';
      Input: '<!DOCTYPE html><body xlink:href=foo><svg xlink:href=foo></svg>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     xlink:href="foo' +
      '"'#10'|     <svg svg>'#10'|       xlink href="foo"'),
    (Name: 'tests10 24'; Container: '';
      Input: '<!DOCTYPE html><body xlink:href=foo xml:lang=en><svg><g xml:lang=en xlink:href=foo></g></svg>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     xlink:href="foo' +
      '"'#10'|     xml:lang="en"'#10'|     <svg svg>'#10'|       <svg g>'#10'|         xlink href="foo"'#10 +
      '|         xml lang="en"'),
    (Name: 'tests10 25'; Container: '';
      Input: '<!DOCTYPE html><body xlink:href=foo xml:lang=en><svg><g xml:lang=en xlink:href=foo /></svg>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     xlink:href="foo' +
      '"'#10'|     xml:lang="en"'#10'|     <svg svg>'#10'|       <svg g>'#10'|         xlink href="foo"'#10 +
      '|         xml lang="en"'),
    (Name: 'tests10 26'; Container: '';
      Input: '<!DOCTYPE html><body xlink:href=foo xml:lang=en><svg><g xml:lang=en xlink:href=foo />bar</svg>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     xlink:href="foo' +
      '"'#10'|     xml:lang="en"'#10'|     <svg svg>'#10'|       <svg g>'#10'|         xlink href="foo"'#10 +
      '|         xml lang="en"'#10'|       "bar"'),
    (Name: 'tests10 27'; Container: '';
      Input: '<svg></path>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'),
    (Name: 'tests10 28'; Container: '';
      Input: '<div><svg></div>a';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       <svg svg>'#10'|    ' +
      ' "a"'),
    (Name: 'tests10 29'; Container: '';
      Input: '<div><svg><path></div>a';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       <svg svg>'#10'|    ' +
      '     <svg path>'#10'|     "a"'),
    (Name: 'tests10 30'; Container: '';
      Input: '<div><svg><path></svg><path>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       <svg svg>'#10'|    ' +
      '     <svg path>'#10'|       <path>'),
    (Name: 'tests10 31'; Container: '';
      Input: '<div><svg><path><foreignObject><math></div>a';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       <svg svg>'#10'|    ' +
      '     <svg path>'#10'|           <svg foreignObject>'#10'|             <math math>'#10'|             ' +
      '  "a"'),
    (Name: 'tests10 32'; Container: '';
      Input: '<div><svg><path><foreignObject><p></div>a';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       <svg svg>'#10'|    ' +
      '     <svg path>'#10'|           <svg foreignObject>'#10'|             <p>'#10'|               "a"'),
    (Name: 'tests10 33'; Container: '';
      Input: '<!DOCTYPE html><svg><desc><div><svg><ul>a';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|' +
      '       <svg desc>'#10'|         <div>'#10'|           <svg svg>'#10'|           <ul>'#10'|          ' +
      '   "a"'),
    (Name: 'tests10 34'; Container: '';
      Input: '<!DOCTYPE html><svg><desc><svg><ul>a';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|' +
      '       <svg desc>'#10'|         <svg svg>'#10'|         <ul>'#10'|           "a"'),
    (Name: 'tests10 35'; Container: '';
      Input: '<!DOCTYPE html><p><svg><desc><p>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' <svg svg>'#10'|         <svg desc>'#10'|           <p>'),
    (Name: 'tests10 36'; Container: '';
      Input: '<!DOCTYPE html><p><svg><title><p>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' <svg svg>'#10'|         <svg title>'#10'|           <p>'),
    (Name: 'tests10 37'; Container: '';
      Input: '<div><svg><path><foreignObject><p></foreignObject><p>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       <svg svg>'#10'|    ' +
      '     <svg path>'#10'|           <svg foreignObject>'#10'|             <p>'#10'|             <p>'),
    (Name: 'tests10 38'; Container: '';
      Input: '<math><mi><div><object><div><span></span></div></object></div></mi><mi>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'#10'|       <math mi>'#10 +
      '|         <div>'#10'|           <object>'#10'|             <div>'#10'|               <span>'#10'|   ' +
      '    <math mi>'),
    (Name: 'tests10 39'; Container: '';
      Input: '<math><mi><svg><foreignObject><div><div></div></div></foreignObject></svg></mi><mi>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'#10'|       <math mi>'#10 +
      '|         <svg svg>'#10'|           <svg foreignObject>'#10'|             <div>'#10'|               ' +
      '<div>'#10'|       <math mi>'),
    (Name: 'tests10 40'; Container: '';
      Input: '<svg><script></script><path>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|       <svg script>'#10 +
      '|       <svg path>'),
    (Name: 'tests10 41'; Container: '';
      Input: '<table><svg></svg><tr>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|     <table>'#10'|    ' +
      '   <tbody>'#10'|         <tr>'),
    (Name: 'tests10 42'; Container: '';
      Input: '<math><mi><mglyph>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'#10'|       <math mi>'#10 +
      '|         <math mglyph>'),
    (Name: 'tests10 43'; Container: '';
      Input: '<math><mi><malignmark>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'#10'|       <math mi>'#10 +
      '|         <math malignmark>'),
    (Name: 'tests10 44'; Container: '';
      Input: '<math><mo><mglyph>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'#10'|       <math mo>'#10 +
      '|         <math mglyph>'),
    (Name: 'tests10 45'; Container: '';
      Input: '<math><mo><malignmark>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'#10'|       <math mo>'#10 +
      '|         <math malignmark>'),
    (Name: 'tests10 46'; Container: '';
      Input: '<math><mn><mglyph>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'#10'|       <math mn>'#10 +
      '|         <math mglyph>'),
    (Name: 'tests10 47'; Container: '';
      Input: '<math><mn><malignmark>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'#10'|       <math mn>'#10 +
      '|         <math malignmark>'),
    (Name: 'tests10 48'; Container: '';
      Input: '<math><ms><mglyph>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'#10'|       <math ms>'#10 +
      '|         <math mglyph>'),
    (Name: 'tests10 49'; Container: '';
      Input: '<math><ms><malignmark>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'#10'|       <math ms>'#10 +
      '|         <math malignmark>'),
    (Name: 'tests10 50'; Container: '';
      Input: '<math><mtext><mglyph>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'#10'|       <math mtext>'#10 +
      '|         <math mglyph>'),
    (Name: 'tests10 51'; Container: '';
      Input: '<math><mtext><malignmark>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'#10'|       <math mtext>'#10 +
      '|         <math malignmark>'),
    (Name: 'tests10 52'; Container: '';
      Input: '<math><annotation-xml><svg></svg></annotation-xml><mi>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'#10'|       <math annotat' +
      'ion-xml>'#10'|         <svg svg>'#10'|       <math mi>'),
    (Name: 'tests10 53'; Container: '';
      Input: '<math><annotation-xml><svg><foreignObject><div><math><mi></mi></math><span></span></div></foreignObj' +
      'ect><path></path></svg></annotation-xml><mi>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'#10'|       <math annotat' +
      'ion-xml>'#10'|         <svg svg>'#10'|           <svg foreignObject>'#10'|             <div>'#10'|  ' +
      '             <math math>'#10'|                 <math mi>'#10'|               <span>'#10'|           ' +
      '<svg path>'#10'|       <math mi>'),
    (Name: 'tests10 54'; Container: '';
      Input: '<math><annotation-xml><svg><foreignObject><math><mi><svg></svg></mi><mo></mo></math><span></span></f' +
      'oreignObject><path></path></svg></annotation-xml><mi>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'#10'|       <math annotat' +
      'ion-xml>'#10'|         <svg svg>'#10'|           <svg foreignObject>'#10'|             <math math>'#10 +
      '|               <math mi>'#10'|                 <svg svg>'#10'|               <math mo>'#10'|       ' +
      '      <span>'#10'|           <svg path>'#10'|       <math mi>'),
    (Name: 'tests11 1'; Container: '';
      Input: '<!DOCTYPE html><body><svg attributeName='''' attributeType='''' baseFrequency='''' baseProfile='''' ' +
      'calcMode='''' clipPathUnits='''' diffuseConstant='''' edgeMode='''' filterUnits='''' glyphRef='''' g' +
      'radientTransform='''' gradientUnits='''' kernelMatrix='''' kernelUnitLength='''' keyPoints='''' keyS' +
      'plines='''' keyTimes='''' lengthAdjust='''' limitingConeAngle='''' markerHeight='''' markerUnits=''''' +
      ' markerWidth='''' maskContentUnits='''' maskUnits='''' numOctaves='''' pathLength='''' patternConten' +
      'tUnits='''' patternTransform='''' patternUnits='''' pointsAtX='''' pointsAtY='''' pointsAtZ='''' pre' +
      'serveAlpha='''' preserveAspectRatio='''' primitiveUnits='''' refX='''' refY='''' repeatCount='''' re' +
      'peatDur='''' requiredExtensions='''' requiredFeatures='''' specularConstant='''' specularExponent=''' +
      ''' spreadMethod='''' startOffset='''' stdDeviation='''' stitchTiles='''' surfaceScale='''' systemLan' +
      'guage='''' tableValues='''' targetX='''' targetY='''' textLength='''' viewBox='''' viewTarget='''' x' +
      'ChannelSelector='''' yChannelSelector='''' zoomAndPan=''''></svg>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|' +
      '       attributeName=""'#10'|       attributeType=""'#10'|       baseFrequency=""'#10'|       basePr' +
      'ofile=""'#10'|       calcMode=""'#10'|       clipPathUnits=""'#10'|       diffuseConstant=""'#10'|  ' +
      '     edgeMode=""'#10'|       filterUnits=""'#10'|       glyphRef=""'#10'|       gradientTransform=""' +
      #10'|       gradientUnits=""'#10'|       kernelMatrix=""'#10'|       kernelUnitLength=""'#10'|       ' +
      'keyPoints=""'#10'|       keySplines=""'#10'|       keyTimes=""'#10'|       lengthAdjust=""'#10'|    ' +
      '   limitingConeAngle=""'#10'|       markerHeight=""'#10'|       markerUnits=""'#10'|       markerWid' +
      'th=""'#10'|       maskContentUnits=""'#10'|       maskUnits=""'#10'|       numOctaves=""'#10'|      ' +
      ' pathLength=""'#10'|       patternContentUnits=""'#10'|       patternTransform=""'#10'|       patter' +
      'nUnits=""'#10'|       pointsAtX=""'#10'|       pointsAtY=""'#10'|       pointsAtZ=""'#10'|       pre' +
      'serveAlpha=""'#10'|       preserveAspectRatio=""'#10'|       primitiveUnits=""'#10'|       refX=""'#10 +
      '|       refY=""'#10'|       repeatCount=""'#10'|       repeatDur=""'#10'|       requiredExtensions="' +
      '"'#10'|       requiredFeatures=""'#10'|       specularConstant=""'#10'|       specularExponent=""'#10 +
      '|       spreadMethod=""'#10'|       startOffset=""'#10'|       stdDeviation=""'#10'|       stitchTil' +
      'es=""'#10'|       surfaceScale=""'#10'|       systemLanguage=""'#10'|       tableValues=""'#10'|    ' +
      '   targetX=""'#10'|       targetY=""'#10'|       textLength=""'#10'|       viewBox=""'#10'|       vi' +
      'ewTarget=""'#10'|       xChannelSelector=""'#10'|       yChannelSelector=""'#10'|       zoomAndPan="' +
      '"'),
    (Name: 'tests11 2'; Container: '';
      Input: '<!DOCTYPE html><BODY><SVG ATTRIBUTENAME='''' ATTRIBUTETYPE='''' BASEFREQUENCY='''' BASEPROFILE='''' ' +
      'CALCMODE='''' CLIPPATHUNITS='''' DIFFUSECONSTANT='''' EDGEMODE='''' FILTERUNITS='''' GLYPHREF='''' G' +
      'RADIENTTRANSFORM='''' GRADIENTUNITS='''' KERNELMATRIX='''' KERNELUNITLENGTH='''' KEYPOINTS='''' KEYS' +
      'PLINES='''' KEYTIMES='''' LENGTHADJUST='''' LIMITINGCONEANGLE='''' MARKERHEIGHT='''' MARKERUNITS=''''' +
      ' MARKERWIDTH='''' MASKCONTENTUNITS='''' MASKUNITS='''' NUMOCTAVES='''' PATHLENGTH='''' PATTERNCONTEN' +
      'TUNITS='''' PATTERNTRANSFORM='''' PATTERNUNITS='''' POINTSATX='''' POINTSATY='''' POINTSATZ='''' PRE' +
      'SERVEALPHA='''' PRESERVEASPECTRATIO='''' PRIMITIVEUNITS='''' REFX='''' REFY='''' REPEATCOUNT='''' RE' +
      'PEATDUR='''' REQUIREDEXTENSIONS='''' REQUIREDFEATURES='''' SPECULARCONSTANT='''' SPECULAREXPONENT=''' +
      ''' SPREADMETHOD='''' STARTOFFSET='''' STDDEVIATION='''' STITCHTILES='''' SURFACESCALE='''' SYSTEMLAN' +
      'GUAGE='''' TABLEVALUES='''' TARGETX='''' TARGETY='''' TEXTLENGTH='''' VIEWBOX='''' VIEWTARGET='''' X' +
      'CHANNELSELECTOR='''' YCHANNELSELECTOR='''' ZOOMANDPAN=''''></SVG>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|' +
      '       attributeName=""'#10'|       attributeType=""'#10'|       baseFrequency=""'#10'|       basePr' +
      'ofile=""'#10'|       calcMode=""'#10'|       clipPathUnits=""'#10'|       diffuseConstant=""'#10'|  ' +
      '     edgeMode=""'#10'|       filterUnits=""'#10'|       glyphRef=""'#10'|       gradientTransform=""' +
      #10'|       gradientUnits=""'#10'|       kernelMatrix=""'#10'|       kernelUnitLength=""'#10'|       ' +
      'keyPoints=""'#10'|       keySplines=""'#10'|       keyTimes=""'#10'|       lengthAdjust=""'#10'|    ' +
      '   limitingConeAngle=""'#10'|       markerHeight=""'#10'|       markerUnits=""'#10'|       markerWid' +
      'th=""'#10'|       maskContentUnits=""'#10'|       maskUnits=""'#10'|       numOctaves=""'#10'|      ' +
      ' pathLength=""'#10'|       patternContentUnits=""'#10'|       patternTransform=""'#10'|       patter' +
      'nUnits=""'#10'|       pointsAtX=""'#10'|       pointsAtY=""'#10'|       pointsAtZ=""'#10'|       pre' +
      'serveAlpha=""'#10'|       preserveAspectRatio=""'#10'|       primitiveUnits=""'#10'|       refX=""'#10 +
      '|       refY=""'#10'|       repeatCount=""'#10'|       repeatDur=""'#10'|       requiredExtensions="' +
      '"'#10'|       requiredFeatures=""'#10'|       specularConstant=""'#10'|       specularExponent=""'#10 +
      '|       spreadMethod=""'#10'|       startOffset=""'#10'|       stdDeviation=""'#10'|       stitchTil' +
      'es=""'#10'|       surfaceScale=""'#10'|       systemLanguage=""'#10'|       tableValues=""'#10'|    ' +
      '   targetX=""'#10'|       targetY=""'#10'|       textLength=""'#10'|       viewBox=""'#10'|       vi' +
      'ewTarget=""'#10'|       xChannelSelector=""'#10'|       yChannelSelector=""'#10'|       zoomAndPan="' +
      '"'),
    (Name: 'tests11 3'; Container: '';
      Input: '<!DOCTYPE html><body><svg attributename='''' attributetype='''' basefrequency='''' baseprofile='''' ' +
      'calcmode='''' clippathunits='''' diffuseconstant='''' edgemode='''' filterunits='''' filterres='''' ' +
      'glyphref='''' gradienttransform='''' gradientunits='''' kernelmatrix='''' kernelunitlength='''' keyp' +
      'oints='''' keysplines='''' keytimes='''' lengthadjust='''' limitingconeangle='''' markerheight='''' ' +
      'markerunits='''' markerwidth='''' maskcontentunits='''' maskunits='''' numoctaves='''' pathlength=''' +
      ''' patterncontentunits='''' patterntransform='''' patternunits='''' pointsatx='''' pointsaty='''' po' +
      'intsatz='''' preservealpha='''' preserveaspectratio='''' primitiveunits='''' refx='''' refy='''' rep' +
      'eatcount='''' repeatdur='''' requiredextensions='''' requiredfeatures='''' specularconstant='''' spe' +
      'cularexponent='''' spreadmethod='''' startoffset='''' stddeviation='''' stitchtiles='''' surfacescal' +
      'e='''' systemlanguage='''' tablevalues='''' targetx='''' targety='''' textlength='''' viewbox='''' v' +
      'iewtarget='''' xchannelselector='''' ychannelselector='''' zoomandpan=''''></svg>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|' +
      '       attributeName=""'#10'|       attributeType=""'#10'|       baseFrequency=""'#10'|       basePr' +
      'ofile=""'#10'|       calcMode=""'#10'|       clipPathUnits=""'#10'|       diffuseConstant=""'#10'|  ' +
      '     edgeMode=""'#10'|       filterUnits=""'#10'|       filterres=""'#10'|       glyphRef=""'#10'|  ' +
      '     gradientTransform=""'#10'|       gradientUnits=""'#10'|       kernelMatrix=""'#10'|       kerne' +
      'lUnitLength=""'#10'|       keyPoints=""'#10'|       keySplines=""'#10'|       keyTimes=""'#10'|     ' +
      '  lengthAdjust=""'#10'|       limitingConeAngle=""'#10'|       markerHeight=""'#10'|       markerUni' +
      'ts=""'#10'|       markerWidth=""'#10'|       maskContentUnits=""'#10'|       maskUnits=""'#10'|     ' +
      '  numOctaves=""'#10'|       pathLength=""'#10'|       patternContentUnits=""'#10'|       patternTran' +
      'sform=""'#10'|       patternUnits=""'#10'|       pointsAtX=""'#10'|       pointsAtY=""'#10'|       p' +
      'ointsAtZ=""'#10'|       preserveAlpha=""'#10'|       preserveAspectRatio=""'#10'|       primitiveUni' +
      'ts=""'#10'|       refX=""'#10'|       refY=""'#10'|       repeatCount=""'#10'|       repeatDur=""'#10 +
      '|       requiredExtensions=""'#10'|       requiredFeatures=""'#10'|       specularConstant=""'#10'| ' +
      '      specularExponent=""'#10'|       spreadMethod=""'#10'|       startOffset=""'#10'|       stdDevi' +
      'ation=""'#10'|       stitchTiles=""'#10'|       surfaceScale=""'#10'|       systemLanguage=""'#10'| ' +
      '      tableValues=""'#10'|       targetX=""'#10'|       targetY=""'#10'|       textLength=""'#10'|  ' +
      '     viewBox=""'#10'|       viewTarget=""'#10'|       xChannelSelector=""'#10'|       yChannelSelect' +
      'or=""'#10'|       zoomAndPan=""'),
    (Name: 'tests11 4'; Container: '';
      Input: '<!DOCTYPE html><body><math attributeName='''' attributeType='''' baseFrequency='''' baseProfile=''''' +
      ' calcMode='''' clipPathUnits='''' diffuseConstant='''' edgeMode='''' filterUnits='''' glyphRef='''' ' +
      'gradientTransform='''' gradientUnits='''' kernelMatrix='''' kernelUnitLength='''' keyPoints='''' key' +
      'Splines='''' keyTimes='''' lengthAdjust='''' limitingConeAngle='''' markerHeight='''' markerUnits=''' +
      ''' markerWidth='''' maskContentUnits='''' maskUnits='''' numOctaves='''' pathLength='''' patternCont' +
      'entUnits='''' patternTransform='''' patternUnits='''' pointsAtX='''' pointsAtY='''' pointsAtZ='''' p' +
      'reserveAlpha='''' preserveAspectRatio='''' primitiveUnits='''' refX='''' refY='''' repeatCount='''' ' +
      'repeatDur='''' requiredExtensions='''' requiredFeatures='''' specularConstant='''' specularExponent=' +
      ''''' spreadMethod='''' startOffset='''' stdDeviation='''' stitchTiles='''' surfaceScale='''' systemL' +
      'anguage='''' tableValues='''' targetX='''' targetY='''' textLength='''' viewBox='''' viewTarget=''''' +
      ' xChannelSelector='''' yChannelSelector='''' zoomAndPan=''''></math>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'#10 +
      '|       attributename=""'#10'|       attributetype=""'#10'|       basefrequency=""'#10'|       basep' +
      'rofile=""'#10'|       calcmode=""'#10'|       clippathunits=""'#10'|       diffuseconstant=""'#10'| ' +
      '      edgemode=""'#10'|       filterunits=""'#10'|       glyphref=""'#10'|       gradienttransform="' +
      '"'#10'|       gradientunits=""'#10'|       kernelmatrix=""'#10'|       kernelunitlength=""'#10'|    ' +
      '   keypoints=""'#10'|       keysplines=""'#10'|       keytimes=""'#10'|       lengthadjust=""'#10'| ' +
      '      limitingconeangle=""'#10'|       markerheight=""'#10'|       markerunits=""'#10'|       marker' +
      'width=""'#10'|       maskcontentunits=""'#10'|       maskunits=""'#10'|       numoctaves=""'#10'|   ' +
      '    pathlength=""'#10'|       patterncontentunits=""'#10'|       patterntransform=""'#10'|       pat' +
      'ternunits=""'#10'|       pointsatx=""'#10'|       pointsaty=""'#10'|       pointsatz=""'#10'|       ' +
      'preservealpha=""'#10'|       preserveaspectratio=""'#10'|       primitiveunits=""'#10'|       refx="' +
      '"'#10'|       refy=""'#10'|       repeatcount=""'#10'|       repeatdur=""'#10'|       requiredextens' +
      'ions=""'#10'|       requiredfeatures=""'#10'|       specularconstant=""'#10'|       specularexponent' +
      '=""'#10'|       spreadmethod=""'#10'|       startoffset=""'#10'|       stddeviation=""'#10'|       s' +
      'titchtiles=""'#10'|       surfacescale=""'#10'|       systemlanguage=""'#10'|       tablevalues=""'#10 +
      '|       targetx=""'#10'|       targety=""'#10'|       textlength=""'#10'|       viewbox=""'#10'|    ' +
      '   viewtarget=""'#10'|       xchannelselector=""'#10'|       ychannelselector=""'#10'|       zoomand' +
      'pan=""'),
    (Name: 'tests11 5'; Container: '';
      Input: '<!DOCTYPE html><body><svg contentScriptType='''' contentStyleType='''' externalResourcesRequired=''''' +
      ' filterRes=''''></svg>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|' +
      '       contentscripttype=""'#10'|       contentstyletype=""'#10'|       externalresourcesrequired=""' +
      #10'|       filterres=""'),
    (Name: 'tests11 6'; Container: '';
      Input: '<!DOCTYPE html><body><svg CONTENTSCRIPTTYPE='''' CONTENTSTYLETYPE='''' EXTERNALRESOURCESREQUIRED=''''' +
      ' FILTERRES=''''></svg>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|' +
      '       contentscripttype=""'#10'|       contentstyletype=""'#10'|       externalresourcesrequired=""' +
      #10'|       filterres=""'),
    (Name: 'tests11 7'; Container: '';
      Input: '<!DOCTYPE html><body><svg contentscripttype='''' contentstyletype='''' externalresourcesrequired=''''' +
      ' filterres=''''></svg>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|' +
      '       contentscripttype=""'#10'|       contentstyletype=""'#10'|       externalresourcesrequired=""' +
      #10'|       filterres=""'),
    (Name: 'tests11 8'; Container: '';
      Input: '<!DOCTYPE html><body><math contentScriptType='''' contentStyleType='''' externalResourcesRequired=''' +
      ''' filterRes=''''></math>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'#10 +
      '|       contentscripttype=""'#10'|       contentstyletype=""'#10'|       externalresourcesrequired="' +
      '"'#10'|       filterres=""'),
    (Name: 'tests11 9'; Container: '';
      Input: '<!DOCTYPE html><body><svg><altGlyph /><altGlyphDef /><altGlyphItem /><animateColor /><animateMotion ' +
      '/><animateTransform /><clipPath /><feBlend /><feColorMatrix /><feComponentTransfer /><feComposite />' +
      '<feConvolveMatrix /><feDiffuseLighting /><feDisplacementMap /><feDistantLight /><feFlood /><feFuncA ' +
      '/><feFuncB /><feFuncG /><feFuncR /><feGaussianBlur /><feImage /><feMerge /><feMergeNode /><feMorphol' +
      'ogy /><feOffset /><fePointLight /><feSpecularLighting /><feSpotLight /><feTile /><feTurbulence /><fo' +
      'reignObject /><glyphRef /><linearGradient /><radialGradient /><textPath /></svg>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|' +
      '       <svg altGlyph>'#10'|       <svg altGlyphDef>'#10'|       <svg altGlyphItem>'#10'|       <svg ' +
      'animateColor>'#10'|       <svg animateMotion>'#10'|       <svg animateTransform>'#10'|       <svg cl' +
      'ipPath>'#10'|       <svg feBlend>'#10'|       <svg feColorMatrix>'#10'|       <svg feComponentTransf' +
      'er>'#10'|       <svg feComposite>'#10'|       <svg feConvolveMatrix>'#10'|       <svg feDiffuseLight' +
      'ing>'#10'|       <svg feDisplacementMap>'#10'|       <svg feDistantLight>'#10'|       <svg feFlood>'#10 +
      '|       <svg feFuncA>'#10'|       <svg feFuncB>'#10'|       <svg feFuncG>'#10'|       <svg feFuncR>'#10 +
      '|       <svg feGaussianBlur>'#10'|       <svg feImage>'#10'|       <svg feMerge>'#10'|       <svg fe' +
      'MergeNode>'#10'|       <svg feMorphology>'#10'|       <svg feOffset>'#10'|       <svg fePointLight>'#10 +
      '|       <svg feSpecularLighting>'#10'|       <svg feSpotLight>'#10'|       <svg feTile>'#10'|       ' +
      '<svg feTurbulence>'#10'|       <svg foreignObject>'#10'|       <svg glyphRef>'#10'|       <svg linea' +
      'rGradient>'#10'|       <svg radialGradient>'#10'|       <svg textPath>'),
    (Name: 'tests11 10'; Container: '';
      Input: '<!DOCTYPE html><body><svg><altglyph /><altglyphdef /><altglyphitem /><animatecolor /><animatemotion ' +
      '/><animatetransform /><clippath /><feblend /><fecolormatrix /><fecomponenttransfer /><fecomposite />' +
      '<feconvolvematrix /><fediffuselighting /><fedisplacementmap /><fedistantlight /><feflood /><fefunca ' +
      '/><fefuncb /><fefuncg /><fefuncr /><fegaussianblur /><feimage /><femerge /><femergenode /><femorphol' +
      'ogy /><feoffset /><fepointlight /><fespecularlighting /><fespotlight /><fetile /><feturbulence /><fo' +
      'reignobject /><glyphref /><lineargradient /><radialgradient /><textpath /></svg>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|' +
      '       <svg altGlyph>'#10'|       <svg altGlyphDef>'#10'|       <svg altGlyphItem>'#10'|       <svg ' +
      'animateColor>'#10'|       <svg animateMotion>'#10'|       <svg animateTransform>'#10'|       <svg cl' +
      'ipPath>'#10'|       <svg feBlend>'#10'|       <svg feColorMatrix>'#10'|       <svg feComponentTransf' +
      'er>'#10'|       <svg feComposite>'#10'|       <svg feConvolveMatrix>'#10'|       <svg feDiffuseLight' +
      'ing>'#10'|       <svg feDisplacementMap>'#10'|       <svg feDistantLight>'#10'|       <svg feFlood>'#10 +
      '|       <svg feFuncA>'#10'|       <svg feFuncB>'#10'|       <svg feFuncG>'#10'|       <svg feFuncR>'#10 +
      '|       <svg feGaussianBlur>'#10'|       <svg feImage>'#10'|       <svg feMerge>'#10'|       <svg fe' +
      'MergeNode>'#10'|       <svg feMorphology>'#10'|       <svg feOffset>'#10'|       <svg fePointLight>'#10 +
      '|       <svg feSpecularLighting>'#10'|       <svg feSpotLight>'#10'|       <svg feTile>'#10'|       ' +
      '<svg feTurbulence>'#10'|       <svg foreignObject>'#10'|       <svg glyphRef>'#10'|       <svg linea' +
      'rGradient>'#10'|       <svg radialGradient>'#10'|       <svg textPath>'),
    (Name: 'tests11 11'; Container: '';
      Input: '<!DOCTYPE html><BODY><SVG><ALTGLYPH /><ALTGLYPHDEF /><ALTGLYPHITEM /><ANIMATECOLOR /><ANIMATEMOTION ' +
      '/><ANIMATETRANSFORM /><CLIPPATH /><FEBLEND /><FECOLORMATRIX /><FECOMPONENTTRANSFER /><FECOMPOSITE />' +
      '<FECONVOLVEMATRIX /><FEDIFFUSELIGHTING /><FEDISPLACEMENTMAP /><FEDISTANTLIGHT /><FEFLOOD /><FEFUNCA ' +
      '/><FEFUNCB /><FEFUNCG /><FEFUNCR /><FEGAUSSIANBLUR /><FEIMAGE /><FEMERGE /><FEMERGENODE /><FEMORPHOL' +
      'OGY /><FEOFFSET /><FEPOINTLIGHT /><FESPECULARLIGHTING /><FESPOTLIGHT /><FETILE /><FETURBULENCE /><FO' +
      'REIGNOBJECT /><GLYPHREF /><LINEARGRADIENT /><RADIALGRADIENT /><TEXTPATH /></SVG>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|' +
      '       <svg altGlyph>'#10'|       <svg altGlyphDef>'#10'|       <svg altGlyphItem>'#10'|       <svg ' +
      'animateColor>'#10'|       <svg animateMotion>'#10'|       <svg animateTransform>'#10'|       <svg cl' +
      'ipPath>'#10'|       <svg feBlend>'#10'|       <svg feColorMatrix>'#10'|       <svg feComponentTransf' +
      'er>'#10'|       <svg feComposite>'#10'|       <svg feConvolveMatrix>'#10'|       <svg feDiffuseLight' +
      'ing>'#10'|       <svg feDisplacementMap>'#10'|       <svg feDistantLight>'#10'|       <svg feFlood>'#10 +
      '|       <svg feFuncA>'#10'|       <svg feFuncB>'#10'|       <svg feFuncG>'#10'|       <svg feFuncR>'#10 +
      '|       <svg feGaussianBlur>'#10'|       <svg feImage>'#10'|       <svg feMerge>'#10'|       <svg fe' +
      'MergeNode>'#10'|       <svg feMorphology>'#10'|       <svg feOffset>'#10'|       <svg fePointLight>'#10 +
      '|       <svg feSpecularLighting>'#10'|       <svg feSpotLight>'#10'|       <svg feTile>'#10'|       ' +
      '<svg feTurbulence>'#10'|       <svg foreignObject>'#10'|       <svg glyphRef>'#10'|       <svg linea' +
      'rGradient>'#10'|       <svg radialGradient>'#10'|       <svg textPath>'),
    (Name: 'tests11 12'; Container: '';
      Input: '<!DOCTYPE html><body><math><altGlyph /><altGlyphDef /><altGlyphItem /><animateColor /><animateMotion' +
      ' /><animateTransform /><clipPath /><feBlend /><feColorMatrix /><feComponentTransfer /><feComposite /' +
      '><feConvolveMatrix /><feDiffuseLighting /><feDisplacementMap /><feDistantLight /><feFlood /><feFuncA' +
      ' /><feFuncB /><feFuncG /><feFuncR /><feGaussianBlur /><feImage /><feMerge /><feMergeNode /><feMorpho' +
      'logy /><feOffset /><fePointLight /><feSpecularLighting /><feSpotLight /><feTile /><feTurbulence /><f' +
      'oreignObject /><glyphRef /><linearGradient /><radialGradient /><textPath /></math>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'#10 +
      '|       <math altglyph>'#10'|       <math altglyphdef>'#10'|       <math altglyphitem>'#10'|       <' +
      'math animatecolor>'#10'|       <math animatemotion>'#10'|       <math animatetransform>'#10'|       ' +
      '<math clippath>'#10'|       <math feblend>'#10'|       <math fecolormatrix>'#10'|       <math fecomp' +
      'onenttransfer>'#10'|       <math fecomposite>'#10'|       <math feconvolvematrix>'#10'|       <math ' +
      'fediffuselighting>'#10'|       <math fedisplacementmap>'#10'|       <math fedistantlight>'#10'|     ' +
      '  <math feflood>'#10'|       <math fefunca>'#10'|       <math fefuncb>'#10'|       <math fefuncg>'#10 +
      '|       <math fefuncr>'#10'|       <math fegaussianblur>'#10'|       <math feimage>'#10'|       <mat' +
      'h femerge>'#10'|       <math femergenode>'#10'|       <math femorphology>'#10'|       <math feoffset' +
      '>'#10'|       <math fepointlight>'#10'|       <math fespecularlighting>'#10'|       <math fespotligh' +
      't>'#10'|       <math fetile>'#10'|       <math feturbulence>'#10'|       <math foreignobject>'#10'| ' +
      '      <math glyphref>'#10'|       <math lineargradient>'#10'|       <math radialgradient>'#10'|     ' +
      '  <math textpath>'),
    (Name: 'tests11 13'; Container: '';
      Input: '<!DOCTYPE html><body><svg><solidColor /></svg>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|' +
      '       <svg solidcolor>'),
    (Name: 'tests12 1'; Container: '';
      Input: '<!DOCTYPE html><body><p>foo<math><mtext><i>baz</i></mtext><annotation-xml><svg><desc><b>eggs</b></de' +
      'sc><g><foreignObject><P>spam<TABLE><tr><td><img></td></table></foreignObject></g><g>quux</g></svg></' +
      'annotation-xml></math>bar';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' "foo"'#10'|       <math math>'#10'|         <math mtext>'#10'|           <i>'#10'|             "baz' +
      '"'#10'|         <math annotation-xml>'#10'|           <svg svg>'#10'|             <svg desc>'#10'|  ' +
      '             <b>'#10'|                 "eggs"'#10'|             <svg g>'#10'|               <svg for' +
      'eignObject>'#10'|                 <p>'#10'|                   "spam"'#10'|                 <table>'#10 +
      '|                   <tbody>'#10'|                     <tr>'#10'|                       <td>'#10'|   ' +
      '                      <img>'#10'|             <svg g>'#10'|               "quux"'#10'|       "bar"'),
    (Name: 'tests12 2'; Container: '';
      Input: '<!DOCTYPE html><body>foo<math><mtext><i>baz</i></mtext><annotation-xml><svg><desc><b>eggs</b></desc>' +
      '<g><foreignObject><P>spam<TABLE><tr><td><img></td></table></foreignObject></g><g>quux</g></svg></ann' +
      'otation-xml></math>bar';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "foo"'#10'|    ' +
      ' <math math>'#10'|       <math mtext>'#10'|         <i>'#10'|           "baz"'#10'|       <math anno' +
      'tation-xml>'#10'|         <svg svg>'#10'|           <svg desc>'#10'|             <b>'#10'|          ' +
      '     "eggs"'#10'|           <svg g>'#10'|             <svg foreignObject>'#10'|               <p>'#10 +
      '|                 "spam"'#10'|               <table>'#10'|                 <tbody>'#10'|            ' +
      '       <tr>'#10'|                     <td>'#10'|                       <img>'#10'|           <svg g>' +
      #10'|             "quux"'#10'|     "bar"'),
    (Name: 'tests14 1'; Container: '';
      Input: '<!DOCTYPE html><html><body><xyz:abc></xyz:abc>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <xyz:abc>'),
    (Name: 'tests14 2'; Container: '';
      Input: '<!DOCTYPE html><html><body><xyz:abc></xyz:abc><span></span>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <xyz:abc>'#10'|' +
      '     <span>'),
    (Name: 'tests14 3'; Container: '';
      Input: '<!DOCTYPE html><html><html abc:def=gh><xyz:abc></xyz:abc>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   abc:def="gh"'#10'|   <head>'#10'|   <body>'#10'|' +
      '     <xyz:abc>'),
    (Name: 'tests14 4'; Container: '';
      Input: '<!DOCTYPE html><html xml:lang=bar><html xml:lang=foo>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   xml:lang="bar"'#10'|   <head>'#10'|   <body>'),
    (Name: 'tests14 5'; Container: '';
      Input: '<!DOCTYPE html><html 123=456>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   123="456"'#10'|   <head>'#10'|   <body>'),
    (Name: 'tests14 6'; Container: '';
      Input: '<!DOCTYPE html><html 123=456><html 789=012>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   123="456"'#10'|   789="012"'#10'|   <head>'#10'|' +
      '   <body>'),
    (Name: 'tests14 7'; Container: '';
      Input: '<!DOCTYPE html><html><body 789=012>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     789="012"'),
    (Name: 'tests15 1'; Container: '';
      Input: '<!DOCTYPE html><p><b><i><u></p> <p>X';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' <b>'#10'|         <i>'#10'|           <u>'#10'|     <b>'#10'|       <i>'#10'|         <u>'#10'|    ' +
      '       " "'#10'|           <p>'#10'|             "X"'),
    (Name: 'tests15 2'; Container: '';
      Input: '<p><b><i><u></p>'#10'<p>X';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|       <b>'#10'|         <i>' +
      #10'|           <u>'#10'|     <b>'#10'|       <i>'#10'|         <u>'#10'|           "'#10'"'#10'|    ' +
      '       <p>'#10'|             "X"'),
    (Name: 'tests15 3'; Container: '';
      Input: '<!doctype html></html> <head>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     " "'),
    (Name: 'tests15 4'; Container: '';
      Input: '<!doctype html></body><meta>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <meta>'),
    (Name: 'tests15 5'; Container: '';
      Input: '<html></html><!-- foo -->';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'| <!--  foo  -->'),
    (Name: 'tests15 6'; Container: '';
      Input: '<!doctype html></body><title>X</title>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <title>'#10'|  ' +
      '     "X"'),
    (Name: 'tests15 7'; Container: '';
      Input: '<!doctype html><table> X<meta></table>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     " X"'#10'|     ' +
      '<meta>'#10'|     <table>'),
    (Name: 'tests15 8'; Container: '';
      Input: '<!doctype html><table> x</table>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     " x"'#10'|     ' +
      '<table>'),
    (Name: 'tests15 9'; Container: '';
      Input: '<!doctype html><table> x </table>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     " x "'#10'|    ' +
      ' <table>'),
    (Name: 'tests15 10'; Container: '';
      Input: '<!doctype html><table><tr> x</table>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     " x"'#10'|     ' +
      '<table>'#10'|       <tbody>'#10'|         <tr>'),
    (Name: 'tests15 11'; Container: '';
      Input: '<!doctype html><table>X<style> <tr>x </style> </table>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "X"'#10'|     <' +
      'table>'#10'|       <style>'#10'|         " <tr>x "'#10'|       " "'),
    (Name: 'tests15 12'; Container: '';
      Input: '<!doctype html><div><table><a>foo</a> <tr><td>bar</td> </tr></table></div>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|    ' +
      '   <a>'#10'|         "foo"'#10'|       <table>'#10'|         " "'#10'|         <tbody>'#10'|        ' +
      '   <tr>'#10'|             <td>'#10'|               "bar"'#10'|             " "'),
    (Name: 'tests15 13'; Container: '';
      Input: '<frame></frame></frame><frameset><frame><frameset><frame></frameset><noframes></frameset><noframes>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <frameset>'#10'|     <frame>'#10'|     <frameset>'#10'|' +
      '       <frame>'#10'|     <noframes>'#10'|       "</frameset><noframes>"'),
    (Name: 'tests15 14'; Container: '';
      Input: '<!DOCTYPE html><object></html>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <object>'),
    (Name: 'tests16 1'; Container: '';
      Input: '<!doctype html><script>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|   <body>'),
    (Name: 'tests16 2'; Container: '';
      Input: '<!doctype html><script>a';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "a"'#10'|' +
      '   <body>'),
    (Name: 'tests16 3'; Container: '';
      Input: '<!doctype html><script><';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<"'#10'|' +
      '   <body>'),
    (Name: 'tests16 4'; Container: '';
      Input: '<!doctype html><script></';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "</"'#10'|' +
      '   <body>'),
    (Name: 'tests16 5'; Container: '';
      Input: '<!doctype html><script></S';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "</S"'#10 +
      '|   <body>'),
    (Name: 'tests16 6'; Container: '';
      Input: '<!doctype html><script></SC';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "</SC"'#10 +
      '|   <body>'),
    (Name: 'tests16 7'; Container: '';
      Input: '<!doctype html><script></SCR';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "</SCR"'#10 +
      '|   <body>'),
    (Name: 'tests16 8'; Container: '';
      Input: '<!doctype html><script></SCRI';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "</SCRI"'#10 +
      '|   <body>'),
    (Name: 'tests16 9'; Container: '';
      Input: '<!doctype html><script></SCRIP';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "</SCRIP"' +
      #10'|   <body>'),
    (Name: 'tests16 10'; Container: '';
      Input: '<!doctype html><script></SCRIPT';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "</SCRIPT' +
      '"'#10'|   <body>'),
    (Name: 'tests16 11'; Container: '';
      Input: '<!doctype html><script></SCRIPT ';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|   <body>'),
    (Name: 'tests16 12'; Container: '';
      Input: '<!doctype html><script></s';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "</s"'#10 +
      '|   <body>'),
    (Name: 'tests16 13'; Container: '';
      Input: '<!doctype html><script></sc';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "</sc"'#10 +
      '|   <body>'),
    (Name: 'tests16 14'; Container: '';
      Input: '<!doctype html><script></scr';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "</scr"'#10 +
      '|   <body>'),
    (Name: 'tests16 15'; Container: '';
      Input: '<!doctype html><script></scri';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "</scri"'#10 +
      '|   <body>'),
    (Name: 'tests16 16'; Container: '';
      Input: '<!doctype html><script></scrip';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "</scrip"' +
      #10'|   <body>'),
    (Name: 'tests16 17'; Container: '';
      Input: '<!doctype html><script></script';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "</script' +
      '"'#10'|   <body>'),
    (Name: 'tests16 18'; Container: '';
      Input: '<!doctype html><script></script ';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|   <body>'),
    (Name: 'tests16 19'; Container: '';
      Input: '<!doctype html><script><!';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!"'#10'|' +
      '   <body>'),
    (Name: 'tests16 20'; Container: '';
      Input: '<!doctype html><script><!a';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!a"'#10 +
      '|   <body>'),
    (Name: 'tests16 21'; Container: '';
      Input: '<!doctype html><script><!-';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!-"'#10 +
      '|   <body>'),
    (Name: 'tests16 22'; Container: '';
      Input: '<!doctype html><script><!-a';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!-a"'#10 +
      '|   <body>'),
    (Name: 'tests16 23'; Container: '';
      Input: '<!doctype html><script><!--';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--"'#10 +
      '|   <body>'),
    (Name: 'tests16 24'; Container: '';
      Input: '<!doctype html><script><!--a';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--a"'#10 +
      '|   <body>'),
    (Name: 'tests16 25'; Container: '';
      Input: '<!doctype html><script><!--<';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<"'#10 +
      '|   <body>'),
    (Name: 'tests16 26'; Container: '';
      Input: '<!doctype html><script><!--<a';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<a"'#10 +
      '|   <body>'),
    (Name: 'tests16 27'; Container: '';
      Input: '<!doctype html><script><!--</';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--</"'#10 +
      '|   <body>'),
    (Name: 'tests16 28'; Container: '';
      Input: '<!doctype html><script><!--</script';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--</sc' +
      'ript"'#10'|   <body>'),
    (Name: 'tests16 29'; Container: '';
      Input: '<!doctype html><script><!--</script ';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--"'#10 +
      '|   <body>'),
    (Name: 'tests16 30'; Container: '';
      Input: '<!doctype html><script><!--<s';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<s"'#10 +
      '|   <body>'),
    (Name: 'tests16 31'; Container: '';
      Input: '<!doctype html><script><!--<script';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<scr' +
      'ipt"'#10'|   <body>'),
    (Name: 'tests16 32'; Container: '';
      Input: '<!doctype html><script><!--<script ';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<scr' +
      'ipt "'#10'|   <body>'),
    (Name: 'tests16 33'; Container: '';
      Input: '<!doctype html><script><!--<script <';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<scr' +
      'ipt <"'#10'|   <body>'),
    (Name: 'tests16 34'; Container: '';
      Input: '<!doctype html><script><!--<script <a';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<scr' +
      'ipt <a"'#10'|   <body>'),
    (Name: 'tests16 35'; Container: '';
      Input: '<!doctype html><script><!--<script </';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<scr' +
      'ipt </"'#10'|   <body>'),
    (Name: 'tests16 36'; Container: '';
      Input: '<!doctype html><script><!--<script </s';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<scr' +
      'ipt </s"'#10'|   <body>'),
    (Name: 'tests16 37'; Container: '';
      Input: '<!doctype html><script><!--<script </script';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<scr' +
      'ipt </script"'#10'|   <body>'),
    (Name: 'tests16 38'; Container: '';
      Input: '<!doctype html><script><!--<script </scripta';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<scr' +
      'ipt </scripta"'#10'|   <body>'),
    (Name: 'tests16 39'; Container: '';
      Input: '<!doctype html><script><!--<script </script ';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<scr' +
      'ipt </script "'#10'|   <body>'),
    (Name: 'tests16 40'; Container: '';
      Input: '<!doctype html><script><!--<script </script>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<scr' +
      'ipt </script>"'#10'|   <body>'),
    (Name: 'tests16 41'; Container: '';
      Input: '<!doctype html><script><!--<script </script/';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<scr' +
      'ipt </script/"'#10'|   <body>'),
    (Name: 'tests16 42'; Container: '';
      Input: '<!doctype html><script><!--<script </script <';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<scr' +
      'ipt </script <"'#10'|   <body>'),
    (Name: 'tests16 43'; Container: '';
      Input: '<!doctype html><script><!--<script </script <a';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<scr' +
      'ipt </script <a"'#10'|   <body>'),
    (Name: 'tests16 44'; Container: '';
      Input: '<!doctype html><script><!--<script </script </';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<scr' +
      'ipt </script </"'#10'|   <body>'),
    (Name: 'tests16 45'; Container: '';
      Input: '<!doctype html><script><!--<script </script </script';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<scr' +
      'ipt </script </script"'#10'|   <body>'),
    (Name: 'tests16 46'; Container: '';
      Input: '<!doctype html><script><!--<script </script </script ';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<scr' +
      'ipt </script "'#10'|   <body>'),
    (Name: 'tests16 47'; Container: '';
      Input: '<!doctype html><script><!--<script </script </script/';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<scr' +
      'ipt </script "'#10'|   <body>'),
    (Name: 'tests16 48'; Container: '';
      Input: '<!doctype html><script><!--<script </script </script>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<scr' +
      'ipt </script "'#10'|   <body>'),
    (Name: 'tests16 49'; Container: '';
      Input: '<!doctype html><script><!--<script -';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<scr' +
      'ipt -"'#10'|   <body>'),
    (Name: 'tests16 50'; Container: '';
      Input: '<!doctype html><script><!--<script -a';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<scr' +
      'ipt -a"'#10'|   <body>'),
    (Name: 'tests16 51'; Container: '';
      Input: '<!doctype html><script><!--<script -<';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<scr' +
      'ipt -<"'#10'|   <body>'),
    (Name: 'tests16 52'; Container: '';
      Input: '<!doctype html><script><!--<script --';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<scr' +
      'ipt --"'#10'|   <body>'),
    (Name: 'tests16 53'; Container: '';
      Input: '<!doctype html><script><!--<script --a';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<scr' +
      'ipt --a"'#10'|   <body>'),
    (Name: 'tests16 54'; Container: '';
      Input: '<!doctype html><script><!--<script --<';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<scr' +
      'ipt --<"'#10'|   <body>'),
    (Name: 'tests16 55'; Container: '';
      Input: '<!doctype html><script><!--<script -->';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<scr' +
      'ipt -->"'#10'|   <body>'),
    (Name: 'tests16 56'; Container: '';
      Input: '<!doctype html><script><!--<script --><';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<scr' +
      'ipt --><"'#10'|   <body>'),
    (Name: 'tests16 57'; Container: '';
      Input: '<!doctype html><script><!--<script --></';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<scr' +
      'ipt --></"'#10'|   <body>'),
    (Name: 'tests16 58'; Container: '';
      Input: '<!doctype html><script><!--<script --></script';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<scr' +
      'ipt --></script"'#10'|   <body>'),
    (Name: 'tests16 59'; Container: '';
      Input: '<!doctype html><script><!--<script --></script ';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<scr' +
      'ipt -->"'#10'|   <body>'),
    (Name: 'tests16 60'; Container: '';
      Input: '<!doctype html><script><!--<script --></script/';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<scr' +
      'ipt -->"'#10'|   <body>'),
    (Name: 'tests16 61'; Container: '';
      Input: '<!doctype html><script><!--<script --></script>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<scr' +
      'ipt -->"'#10'|   <body>'),
    (Name: 'tests16 62'; Container: '';
      Input: '<!doctype html><script><!--<script><\/script>--></script>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<scr' +
      'ipt><\/script>-->"'#10'|   <body>'),
    (Name: 'tests16 63'; Container: '';
      Input: '<!doctype html><script><!--<script></scr''+''ipt>--></script>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<scr' +
      'ipt></scr''+''ipt>-->"'#10'|   <body>'),
    (Name: 'tests16 64'; Container: '';
      Input: '<!doctype html><script><!--<script></script><script></script></script>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<scr' +
      'ipt></script><script></script>"'#10'|   <body>'),
    (Name: 'tests16 65'; Container: '';
      Input: '<!doctype html><script><!--<script></script><script></script>--><!--</script>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<scr' +
      'ipt></script><script></script>--><!--"'#10'|   <body>'),
    (Name: 'tests16 66'; Container: '';
      Input: '<!doctype html><script><!--<script></script><script></script>-- ></script>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<scr' +
      'ipt></script><script></script>-- >"'#10'|   <body>'),
    (Name: 'tests16 67'; Container: '';
      Input: '<!doctype html><script><!--<script></script><script></script>- -></script>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<scr' +
      'ipt></script><script></script>- ->"'#10'|   <body>'),
    (Name: 'tests16 68'; Container: '';
      Input: '<!doctype html><script><!--<script></script><script></script>- - ></script>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<scr' +
      'ipt></script><script></script>- - >"'#10'|   <body>'),
    (Name: 'tests16 69'; Container: '';
      Input: '<!doctype html><script><!--<script></script><script></script>-></script>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<scr' +
      'ipt></script><script></script>->"'#10'|   <body>'),
    (Name: 'tests16 70'; Container: '';
      Input: '<!doctype html><script><!--<script>--!></script>X';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<scr' +
      'ipt>--!></script>X"'#10'|   <body>'),
    (Name: 'tests16 71'; Container: '';
      Input: '<!doctype html><script><!--<scr''+''ipt></script>--></script>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<scr' +
      '''+''ipt>"'#10'|   <body>'#10'|     "-->"'),
    (Name: 'tests16 72'; Container: '';
      Input: '<!doctype html><script><!--<script></scr''+''ipt></script>X';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<scr' +
      'ipt></scr''+''ipt></script>X"'#10'|   <body>'),
    (Name: 'tests16 73'; Container: '';
      Input: '<!doctype html><style><!--<style></style>--></style>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <style>'#10'|       "<!--<styl' +
      'e>"'#10'|   <body>'#10'|     "-->"'),
    (Name: 'tests16 74'; Container: '';
      Input: '<!doctype html><style><!--</style>X';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <style>'#10'|       "<!--"'#10 +
      '|   <body>'#10'|     "X"'),
    (Name: 'tests16 75'; Container: '';
      Input: '<!doctype html><style><!--...</style>...--></style>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <style>'#10'|       "<!--..."'#10 +
      '|   <body>'#10'|     "...-->"'),
    (Name: 'tests16 76'; Container: '';
      Input: '<!doctype html><style><!--<br><html xmlns:v="urn:schemas-microsoft-com:vml"><!--[if !mso]><style></s' +
      'tyle>X';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <style>'#10'|       "<!--<br><' +
      'html xmlns:v="urn:schemas-microsoft-com:vml"><!--[if !mso]><style>"'#10'|   <body>'#10'|     "X"'),
    (Name: 'tests16 77'; Container: '';
      Input: '<!doctype html><style><!--...<style><!--...--!></style>--></style>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <style>'#10'|       "<!--...<s' +
      'tyle><!--...--!>"'#10'|   <body>'#10'|     "-->"'),
    (Name: 'tests16 78'; Container: '';
      Input: '<!doctype html><style><!--...</style><!-- --><style>@import ...</style>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <style>'#10'|       "<!--..."'#10 +
      '|     <!--   -->'#10'|     <style>'#10'|       "@import ..."'#10'|   <body>'),
    (Name: 'tests16 79'; Container: '';
      Input: '<!doctype html><style>...<style><!--...</style><!-- --></style>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <style>'#10'|       "...<style' +
      '><!--..."'#10'|     <!--   -->'#10'|   <body>'),
    (Name: 'tests16 80'; Container: '';
      Input: '<!doctype html><style>...<!--[if IE]><style>...</style>X';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <style>'#10'|       "...<!--[i' +
      'f IE]><style>..."'#10'|   <body>'#10'|     "X"'),
    (Name: 'tests16 81'; Container: '';
      Input: '<!doctype html><title><!--<title></title>--></title>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <title>'#10'|       "<!--<titl' +
      'e>"'#10'|   <body>'#10'|     "-->"'),
    (Name: 'tests16 82'; Container: '';
      Input: '<!doctype html><title>&lt;/title></title>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <title>'#10'|       "</title>"' +
      #10'|   <body>'),
    (Name: 'tests16 83'; Container: '';
      Input: '<!doctype html><title>foo/title><link></head><body>X';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <title>'#10'|       "foo/title' +
      '><link></head><body>X"'#10'|   <body>'),
    (Name: 'tests16 84'; Container: '';
      Input: '<!doctype html><noscript><!--<noscript></noscript>--></noscript>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <noscript>'#10'|       "<!--<n' +
      'oscript>"'#10'|   <body>'#10'|     "-->"'),
    (Name: 'tests16 85'; Container: '';
      Input: '<!doctype html><noscript><!--</noscript>X<noscript>--></noscript>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <noscript>'#10'|       "<!--"'#10 +
      '|   <body>'#10'|     "X"'#10'|     <noscript>'#10'|       "-->"'),
    (Name: 'tests16 86'; Container: '';
      Input: '<!doctype html><noscript><iframe></noscript>X';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <noscript>'#10'|       "<ifram' +
      'e>"'#10'|   <body>'#10'|     "X"'),
    (Name: 'tests16 87'; Container: '';
      Input: '<!doctype html><noframes><!--<noframes></noframes>--></noframes>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <noframes>'#10'|       "<!--<n' +
      'oframes>"'#10'|   <body>'#10'|     "-->"'),
    (Name: 'tests16 88'; Container: '';
      Input: '<!doctype html><noframes><body><script><!--...</script></body></noframes></html>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <noframes>'#10'|       "<body>' +
      '<script><!--...</script></body>"'#10'|   <body>'),
    (Name: 'tests16 89'; Container: '';
      Input: '<!doctype html><textarea><!--<textarea></textarea>--></textarea>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <textarea>'#10'|' +
      '       "<!--<textarea>"'#10'|     "-->"'),
    (Name: 'tests16 90'; Container: '';
      Input: '<!doctype html><textarea>&lt;/textarea></textarea>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <textarea>'#10'|' +
      '       "</textarea>"'),
    (Name: 'tests16 91'; Container: '';
      Input: '<!doctype html><textarea>&lt;</textarea>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <textarea>'#10'|' +
      '       "<"'),
    (Name: 'tests16 92'; Container: '';
      Input: '<!doctype html><textarea>a&lt;b</textarea>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <textarea>'#10'|' +
      '       "a<b"'),
    (Name: 'tests16 93'; Container: '';
      Input: '<!doctype html><iframe><!--<iframe></iframe>--></iframe>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <iframe>'#10'| ' +
      '      "<!--<iframe>"'#10'|     "-->"'),
    (Name: 'tests16 94'; Container: '';
      Input: '<!doctype html><iframe>...<!--X->...<!--/X->...</iframe>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <iframe>'#10'| ' +
      '      "...<!--X->...<!--/X->..."'),
    (Name: 'tests16 95'; Container: '';
      Input: '<!doctype html><xmp><!--<xmp></xmp>--></xmp>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <xmp>'#10'|    ' +
      '   "<!--<xmp>"'#10'|     "-->"'),
    (Name: 'tests16 96'; Container: '';
      Input: '<!doctype html><noembed><!--<noembed></noembed>--></noembed>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <noembed>'#10'|' +
      '       "<!--<noembed>"'#10'|     "-->"'),
    (Name: 'tests16 97'; Container: '';
      Input: '<script>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|   <body>'),
    (Name: 'tests16 98'; Container: '';
      Input: '<script>a';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "a"'#10'|   <body>'),
    (Name: 'tests16 99'; Container: '';
      Input: '<script><';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<"'#10'|   <body>'),
    (Name: 'tests16 100'; Container: '';
      Input: '<script></';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "</"'#10'|   <body>'),
    (Name: 'tests16 101'; Container: '';
      Input: '<script></S';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "</S"'#10'|   <body>'),
    (Name: 'tests16 102'; Container: '';
      Input: '<script></SC';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "</SC"'#10'|   <body>'),
    (Name: 'tests16 103'; Container: '';
      Input: '<script></SCR';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "</SCR"'#10'|   <body>'),
    (Name: 'tests16 104'; Container: '';
      Input: '<script></SCRI';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "</SCRI"'#10'|   <body>'),
    (Name: 'tests16 105'; Container: '';
      Input: '<script></SCRIP';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "</SCRIP"'#10'|   <body>'),
    (Name: 'tests16 106'; Container: '';
      Input: '<script></SCRIPT';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "</SCRIPT"'#10'|   <body>'),
    (Name: 'tests16 107'; Container: '';
      Input: '<script></SCRIPT ';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|   <body>'),
    (Name: 'tests16 108'; Container: '';
      Input: '<script></s';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "</s"'#10'|   <body>'),
    (Name: 'tests16 109'; Container: '';
      Input: '<script></sc';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "</sc"'#10'|   <body>'),
    (Name: 'tests16 110'; Container: '';
      Input: '<script></scr';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "</scr"'#10'|   <body>'),
    (Name: 'tests16 111'; Container: '';
      Input: '<script></scri';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "</scri"'#10'|   <body>'),
    (Name: 'tests16 112'; Container: '';
      Input: '<script></scrip';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "</scrip"'#10'|   <body>'),
    (Name: 'tests16 113'; Container: '';
      Input: '<script></script';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "</script"'#10'|   <body>'),
    (Name: 'tests16 114'; Container: '';
      Input: '<script></script ';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|   <body>'),
    (Name: 'tests16 115'; Container: '';
      Input: '<script><!';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!"'#10'|   <body>'),
    (Name: 'tests16 116'; Container: '';
      Input: '<script><!a';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!a"'#10'|   <body>'),
    (Name: 'tests16 117'; Container: '';
      Input: '<script><!-';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!-"'#10'|   <body>'),
    (Name: 'tests16 118'; Container: '';
      Input: '<script><!-a';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!-a"'#10'|   <body>'),
    (Name: 'tests16 119'; Container: '';
      Input: '<script><!--';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--"'#10'|   <body>'),
    (Name: 'tests16 120'; Container: '';
      Input: '<script><!--a';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--a"'#10'|   <body>'),
    (Name: 'tests16 121'; Container: '';
      Input: '<script><!--<';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<"'#10'|   <body>'),
    (Name: 'tests16 122'; Container: '';
      Input: '<script><!--<a';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<a"'#10'|   <body>'),
    (Name: 'tests16 123'; Container: '';
      Input: '<script><!--</';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--</"'#10'|   <body>'),
    (Name: 'tests16 124'; Container: '';
      Input: '<script><!--</script';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--</script"'#10'|   <body>'),
    (Name: 'tests16 125'; Container: '';
      Input: '<script><!--</script ';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--"'#10'|   <body>'),
    (Name: 'tests16 126'; Container: '';
      Input: '<script><!--<s';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<s"'#10'|   <body>'),
    (Name: 'tests16 127'; Container: '';
      Input: '<script><!--<script';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<script"'#10'|   <body>'),
    (Name: 'tests16 128'; Container: '';
      Input: '<script><!--<script ';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<script "'#10'|   <body>'),
    (Name: 'tests16 129'; Container: '';
      Input: '<script><!--<script <';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<script <"'#10'|   <body>'),
    (Name: 'tests16 130'; Container: '';
      Input: '<script><!--<script <a';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<script <a"'#10'|   <body>'),
    (Name: 'tests16 131'; Container: '';
      Input: '<script><!--<script </';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<script </"'#10'|   <body>'),
    (Name: 'tests16 132'; Container: '';
      Input: '<script><!--<script </s';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<script </s"'#10'|   <body' +
      '>'),
    (Name: 'tests16 133'; Container: '';
      Input: '<script><!--<script </script';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<script </script"'#10'|   ' +
      '<body>'),
    (Name: 'tests16 134'; Container: '';
      Input: '<script><!--<script </scripta';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<script </scripta"'#10'|  ' +
      ' <body>'),
    (Name: 'tests16 135'; Container: '';
      Input: '<script><!--<script </script ';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<script </script "'#10'|  ' +
      ' <body>'),
    (Name: 'tests16 136'; Container: '';
      Input: '<script><!--<script </script>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<script </script>"'#10'|  ' +
      ' <body>'),
    (Name: 'tests16 137'; Container: '';
      Input: '<script><!--<script </script/';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<script </script/"'#10'|  ' +
      ' <body>'),
    (Name: 'tests16 138'; Container: '';
      Input: '<script><!--<script </script <';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<script </script <"'#10'| ' +
      '  <body>'),
    (Name: 'tests16 139'; Container: '';
      Input: '<script><!--<script </script <a';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<script </script <a"'#10'|' +
      '   <body>'),
    (Name: 'tests16 140'; Container: '';
      Input: '<script><!--<script </script </';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<script </script </"'#10'|' +
      '   <body>'),
    (Name: 'tests16 141'; Container: '';
      Input: '<script><!--<script </script </script';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<script </script </script"' +
      #10'|   <body>'),
    (Name: 'tests16 142'; Container: '';
      Input: '<script><!--<script </script </script ';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<script </script "'#10'|  ' +
      ' <body>'),
    (Name: 'tests16 143'; Container: '';
      Input: '<script><!--<script </script </script/';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<script </script "'#10'|  ' +
      ' <body>'),
    (Name: 'tests16 144'; Container: '';
      Input: '<script><!--<script </script </script>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<script </script "'#10'|  ' +
      ' <body>'),
    (Name: 'tests16 145'; Container: '';
      Input: '<script><!--<script -';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<script -"'#10'|   <body>'),
    (Name: 'tests16 146'; Container: '';
      Input: '<script><!--<script -a';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<script -a"'#10'|   <body>'),
    (Name: 'tests16 147'; Container: '';
      Input: '<script><!--<script --';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<script --"'#10'|   <body>'),
    (Name: 'tests16 148'; Container: '';
      Input: '<script><!--<script --a';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<script --a"'#10'|   <body' +
      '>'),
    (Name: 'tests16 149'; Container: '';
      Input: '<script><!--<script -->';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<script -->"'#10'|   <body' +
      '>'),
    (Name: 'tests16 150'; Container: '';
      Input: '<script><!--<script --><';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<script --><"'#10'|   <bod' +
      'y>'),
    (Name: 'tests16 151'; Container: '';
      Input: '<script><!--<script --></';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<script --></"'#10'|   <bo' +
      'dy>'),
    (Name: 'tests16 152'; Container: '';
      Input: '<script><!--<script --></script';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<script --></script"'#10'|' +
      '   <body>'),
    (Name: 'tests16 153'; Container: '';
      Input: '<script><!--<script --></script ';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<script -->"'#10'|   <body' +
      '>'),
    (Name: 'tests16 154'; Container: '';
      Input: '<script><!--<script --></script/';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<script -->"'#10'|   <body' +
      '>'),
    (Name: 'tests16 155'; Container: '';
      Input: '<script><!--<script --></script>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<script -->"'#10'|   <body' +
      '>'),
    (Name: 'tests16 156'; Container: '';
      Input: '<script><!--<script><\/script>--></script>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<script><\/script>-->"'#10 +
      '|   <body>'),
    (Name: 'tests16 157'; Container: '';
      Input: '<script><!--<script></scr''+''ipt>--></script>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<script></scr''+''ipt>-->"' +
      #10'|   <body>'),
    (Name: 'tests16 158'; Container: '';
      Input: '<script><!--<script></script><script></script></script>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<script></script><script><' +
      '/script>"'#10'|   <body>'),
    (Name: 'tests16 159'; Container: '';
      Input: '<script><!--<script></script><script></script>--><!--</script>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<script></script><script><' +
      '/script>--><!--"'#10'|   <body>'),
    (Name: 'tests16 160'; Container: '';
      Input: '<script><!--<script></script><script></script>-- ></script>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<script></script><script><' +
      '/script>-- >"'#10'|   <body>'),
    (Name: 'tests16 161'; Container: '';
      Input: '<script><!--<script></script><script></script>- -></script>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<script></script><script><' +
      '/script>- ->"'#10'|   <body>'),
    (Name: 'tests16 162'; Container: '';
      Input: '<script><!--<script></script><script></script>- - ></script>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<script></script><script><' +
      '/script>- - >"'#10'|   <body>'),
    (Name: 'tests16 163'; Container: '';
      Input: '<script><!--<script></script><script></script>-></script>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<script></script><script><' +
      '/script>->"'#10'|   <body>'),
    (Name: 'tests16 164'; Container: '';
      Input: '<script><!--<script>--!></script>X';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<script>--!></script>X"'#10 +
      '|   <body>'),
    (Name: 'tests16 165'; Container: '';
      Input: '<script><!--<scr''+''ipt></script>--></script>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<scr''+''ipt>"'#10'|   <bo' +
      'dy>'#10'|     "-->"'),
    (Name: 'tests16 166'; Container: '';
      Input: '<script><!--<script></scr''+''ipt></script>X';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "<!--<script></scr''+''ipt></sc' +
      'ript>X"'#10'|   <body>'),
    (Name: 'tests16 167'; Container: '';
      Input: '<style><!--<style></style>--></style>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <style>'#10'|       "<!--<style>"'#10'|   <body>'#10 +
      '|     "-->"'),
    (Name: 'tests16 168'; Container: '';
      Input: '<style><!--</style>X';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <style>'#10'|       "<!--"'#10'|   <body>'#10'|     ' +
      '"X"'),
    (Name: 'tests16 169'; Container: '';
      Input: '<style><!--...</style>...--></style>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <style>'#10'|       "<!--..."'#10'|   <body>'#10'|  ' +
      '   "...-->"'),
    (Name: 'tests16 170'; Container: '';
      Input: '<style><!--<br><html xmlns:v="urn:schemas-microsoft-com:vml"><!--[if !mso]><style></style>X';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <style>'#10'|       "<!--<br><html xmlns:v="urn:sche' +
      'mas-microsoft-com:vml"><!--[if !mso]><style>"'#10'|   <body>'#10'|     "X"'),
    (Name: 'tests16 171'; Container: '';
      Input: '<style><!--...<style><!--...--!></style>--></style>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <style>'#10'|       "<!--...<style><!--...--!>"'#10'|' +
      '   <body>'#10'|     "-->"'),
    (Name: 'tests16 172'; Container: '';
      Input: '<style><!--...</style><!-- --><style>@import ...</style>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <style>'#10'|       "<!--..."'#10'|     <!--   -->'#10 +
      '|     <style>'#10'|       "@import ..."'#10'|   <body>'),
    (Name: 'tests16 173'; Container: '';
      Input: '<style>...<style><!--...</style><!-- --></style>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <style>'#10'|       "...<style><!--..."'#10'|     <!' +
      '--   -->'#10'|   <body>'),
    (Name: 'tests16 174'; Container: '';
      Input: '<style>...<!--[if IE]><style>...</style>X';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <style>'#10'|       "...<!--[if IE]><style>..."'#10'|' +
      '   <body>'#10'|     "X"'),
    (Name: 'tests16 175'; Container: '';
      Input: '<title><!--<title></title>--></title>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <title>'#10'|       "<!--<title>"'#10'|   <body>'#10 +
      '|     "-->"'),
    (Name: 'tests16 176'; Container: '';
      Input: '<title>&lt;/title></title>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <title>'#10'|       "</title>"'#10'|   <body>'),
    (Name: 'tests16 177'; Container: '';
      Input: '<title>foo/title><link></head><body>X';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <title>'#10'|       "foo/title><link></head><body>X"' +
      #10'|   <body>'),
    (Name: 'tests16 178'; Container: '';
      Input: '<noscript><!--<noscript></noscript>--></noscript>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <noscript>'#10'|       "<!--<noscript>"'#10'|   <bod' +
      'y>'#10'|     "-->"'),
    (Name: 'tests16 179'; Container: '';
      Input: '<noscript><!--</noscript>X<noscript>--></noscript>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <noscript>'#10'|       "<!--"'#10'|   <body>'#10'|  ' +
      '   "X"'#10'|     <noscript>'#10'|       "-->"'),
    (Name: 'tests16 180'; Container: '';
      Input: '<noscript><iframe></noscript>X';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <noscript>'#10'|       "<iframe>"'#10'|   <body>'#10 +
      '|     "X"'),
    (Name: 'tests16 181'; Container: '';
      Input: '<noframes><!--<noframes></noframes>--></noframes>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <noframes>'#10'|       "<!--<noframes>"'#10'|   <bod' +
      'y>'#10'|     "-->"'),
    (Name: 'tests16 182'; Container: '';
      Input: '<noframes><body><script><!--...</script></body></noframes></html>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <noframes>'#10'|       "<body><script><!--...</scrip' +
      't></body>"'#10'|   <body>'),
    (Name: 'tests16 183'; Container: '';
      Input: '<textarea><!--<textarea></textarea>--></textarea>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <textarea>'#10'|       "<!--<textarea' +
      '>"'#10'|     "-->"'),
    (Name: 'tests16 184'; Container: '';
      Input: '<textarea>&lt;/textarea></textarea>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <textarea>'#10'|       "</textarea>"'),
    (Name: 'tests16 185'; Container: '';
      Input: '<iframe><!--<iframe></iframe>--></iframe>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <iframe>'#10'|       "<!--<iframe>"'#10 +
      '|     "-->"'),
    (Name: 'tests16 186'; Container: '';
      Input: '<iframe>...<!--X->...<!--/X->...</iframe>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <iframe>'#10'|       "...<!--X->...<!' +
      '--/X->..."'),
    (Name: 'tests16 187'; Container: '';
      Input: '<xmp><!--<xmp></xmp>--></xmp>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <xmp>'#10'|       "<!--<xmp>"'#10'|  ' +
      '   "-->"'),
    (Name: 'tests16 188'; Container: '';
      Input: '<noembed><!--<noembed></noembed>--></noembed>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <noembed>'#10'|       "<!--<noembed>"' +
      #10'|     "-->"'),
    (Name: 'tests16 189'; Container: '';
      Input: '<!doctype html><table>'#10;
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|  ' +
      '     "'#10'"'),
    (Name: 'tests16 190'; Container: '';
      Input: '<!doctype html><table><td><span><font></span><span>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|  ' +
      '     <tbody>'#10'|         <tr>'#10'|           <td>'#10'|             <span>'#10'|               <f' +
      'ont>'#10'|             <font>'#10'|               <span>'),
    (Name: 'tests16 191'; Container: '';
      Input: '<!doctype html><form><table></form><form></table></form>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <form>'#10'|   ' +
      '    <table>'#10'|         <form>'),
    (Name: 'tests17 1'; Container: '';
      Input: '<!doctype html><table><tbody><select><tr>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'#10'| ' +
      '    <table>'#10'|       <tbody>'#10'|         <tr>'),
    (Name: 'tests17 2'; Container: '';
      Input: '<!doctype html><table><tr><select><td>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'#10'| ' +
      '    <table>'#10'|       <tbody>'#10'|         <tr>'#10'|           <td>'),
    (Name: 'tests17 3'; Container: '';
      Input: '<!doctype html><table><tr><td><select><td>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|  ' +
      '     <tbody>'#10'|         <tr>'#10'|           <td>'#10'|             <select>'#10'|           <td>'),
    (Name: 'tests17 4'; Container: '';
      Input: '<!doctype html><table><tr><th><select><td>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|  ' +
      '     <tbody>'#10'|         <tr>'#10'|           <th>'#10'|             <select>'#10'|           <td>'),
    (Name: 'tests17 5'; Container: '';
      Input: '<!doctype html><table><caption><select><tr>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|  ' +
      '     <caption>'#10'|         <select>'#10'|       <tbody>'#10'|         <tr>'),
    (Name: 'tests17 6'; Container: '';
      Input: '<!doctype html><select><tr>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'),
    (Name: 'tests17 7'; Container: '';
      Input: '<!doctype html><select><td>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'),
    (Name: 'tests17 8'; Container: '';
      Input: '<!doctype html><select><th>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'),
    (Name: 'tests17 9'; Container: '';
      Input: '<!doctype html><select><tbody>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'),
    (Name: 'tests17 10'; Container: '';
      Input: '<!doctype html><select><thead>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'),
    (Name: 'tests17 11'; Container: '';
      Input: '<!doctype html><select><tfoot>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'),
    (Name: 'tests17 12'; Container: '';
      Input: '<!doctype html><select><caption>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'),
    (Name: 'tests17 13'; Container: '';
      Input: '<!doctype html><table><tr></table>a';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|  ' +
      '     <tbody>'#10'|         <tr>'#10'|     "a"'),
    (Name: 'tests18 1'; Container: '';
      Input: '<plaintext></plaintext>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <plaintext>'#10'|       "</plaintext>' +
      '"'),
    (Name: 'tests18 2'; Container: '';
      Input: '<!doctype html><plaintext></plaintext>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <plaintext>'#10 +
      '|       "</plaintext>"'),
    (Name: 'tests18 3'; Container: '';
      Input: '<!doctype html><html><plaintext></plaintext>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <plaintext>'#10 +
      '|       "</plaintext>"'),
    (Name: 'tests18 4'; Container: '';
      Input: '<!doctype html><head><plaintext></plaintext>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <plaintext>'#10 +
      '|       "</plaintext>"'),
    (Name: 'tests18 5'; Container: '';
      Input: '<!doctype html></head><plaintext></plaintext>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <plaintext>'#10 +
      '|       "</plaintext>"'),
    (Name: 'tests18 6'; Container: '';
      Input: '<!doctype html><body><plaintext></plaintext>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <plaintext>'#10 +
      '|       "</plaintext>"'),
    (Name: 'tests18 7'; Container: '';
      Input: '<!doctype html><table><plaintext></plaintext>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <plaintext>'#10 +
      '|       "</plaintext>"'#10'|     <table>'),
    (Name: 'tests18 8'; Container: '';
      Input: '<!doctype html><table><tbody><plaintext></plaintext>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <plaintext>'#10 +
      '|       "</plaintext>"'#10'|     <table>'#10'|       <tbody>'),
    (Name: 'tests18 9'; Container: '';
      Input: '<!doctype html><table><tbody><tr><plaintext></plaintext>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <plaintext>'#10 +
      '|       "</plaintext>"'#10'|     <table>'#10'|       <tbody>'#10'|         <tr>'),
    (Name: 'tests18 10'; Container: '';
      Input: '<!doctype html><table><td><plaintext></plaintext>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|  ' +
      '     <tbody>'#10'|         <tr>'#10'|           <td>'#10'|             <plaintext>'#10'|            ' +
      '   "</plaintext>"'),
    (Name: 'tests18 11'; Container: '';
      Input: '<!doctype html><table><caption><plaintext></plaintext>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|  ' +
      '     <caption>'#10'|         <plaintext>'#10'|           "</plaintext>"'),
    (Name: 'tests18 12'; Container: '';
      Input: '<!doctype html><table><colgroup><plaintext></plaintext>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <plaintext>'#10 +
      '|       "</plaintext>"'#10'|     <table>'#10'|       <colgroup>'),
    (Name: 'tests18 13'; Container: '';
      Input: '<!doctype html><select><plaintext></plaintext>X';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'#10'| ' +
      '      <plaintext>'#10'|         "</plaintext>X"'),
    (Name: 'tests18 14'; Container: '';
      Input: '<!doctype html><table><select><plaintext>a<caption>b';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'#10'| ' +
      '      <plaintext>'#10'|         "a<caption>b"'#10'|     <table>'),
    (Name: 'tests18 15'; Container: '';
      Input: '<!doctype html><template><plaintext>a</template>b';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <template>'#10'|       content' +
      #10'|         <plaintext>'#10'|           "a</template>b"'#10'|   <body>'),
    (Name: 'tests18 16'; Container: '';
      Input: '<!doctype html><body></body><plaintext></plaintext>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <plaintext>'#10 +
      '|       "</plaintext>"'),
    (Name: 'tests18 17'; Container: '';
      Input: '<!doctype html><frameset><plaintext></plaintext>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <frameset>'),
    (Name: 'tests18 18'; Container: '';
      Input: '<!doctype html><frameset></frameset><plaintext></plaintext>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <frameset>'),
    (Name: 'tests18 19'; Container: '';
      Input: '<!doctype html><body></body></html><plaintext></plaintext>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <plaintext>'#10 +
      '|       "</plaintext>"'),
    (Name: 'tests18 20'; Container: '';
      Input: '<!doctype html><frameset></frameset></html><plaintext></plaintext>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <frameset>'),
    (Name: 'tests18 21'; Container: '';
      Input: '<!doctype html><svg><plaintext>a</plaintext>b';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|' +
      '       <svg plaintext>'#10'|         "a"'#10'|       "b"'),
    (Name: 'tests18 22'; Container: '';
      Input: '<!doctype html><svg><title><plaintext>a</plaintext>b';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|' +
      '       <svg title>'#10'|         <plaintext>'#10'|           "a</plaintext>b"'),
    (Name: 'tests18 23'; Container: '';
      Input: '<!doctype html><table><tr><style></script></style>abc';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "abc"'#10'|    ' +
      ' <table>'#10'|       <tbody>'#10'|         <tr>'#10'|           <style>'#10'|             "</script>' +
      '"'),
    (Name: 'tests18 24'; Container: '';
      Input: '<!doctype html><table><tr><script></style></script>abc';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "abc"'#10'|    ' +
      ' <table>'#10'|       <tbody>'#10'|         <tr>'#10'|           <script>'#10'|             "</style>' +
      '"'),
    (Name: 'tests18 25'; Container: '';
      Input: '<!doctype html><table><caption><style></script></style>abc';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|  ' +
      '     <caption>'#10'|         <style>'#10'|           "</script>"'#10'|         "abc"'),
    (Name: 'tests18 26'; Container: '';
      Input: '<!doctype html><table><td><style></script></style>abc';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|  ' +
      '     <tbody>'#10'|         <tr>'#10'|           <td>'#10'|             <style>'#10'|               "' +
      '</script>"'#10'|             "abc"'),
    (Name: 'tests18 27'; Container: '';
      Input: '<!doctype html><select><script></style></script>abc';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'#10'| ' +
      '      <script>'#10'|         "</style>"'#10'|       "abc"'),
    (Name: 'tests18 28'; Container: '';
      Input: '<!doctype html><table><select><script></style></script>abc';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'#10'| ' +
      '      <script>'#10'|         "</style>"'#10'|       "abc"'#10'|     <table>'),
    (Name: 'tests18 29'; Container: '';
      Input: '<!doctype html><table><tr><select><script></style></script>abc';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'#10'| ' +
      '      <script>'#10'|         "</style>"'#10'|       "abc"'#10'|     <table>'#10'|       <tbody>'#10'|' +
      '         <tr>'),
    (Name: 'tests18 30'; Container: '';
      Input: '<!doctype html><frameset></frameset><noframes>abc';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <frameset>'#10'|   <noframes>'#10 +
      '|     "abc"'),
    (Name: 'tests18 31'; Container: '';
      Input: '<!doctype html><frameset></frameset><noframes>abc</noframes><!--abc-->';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <frameset>'#10'|   <noframes>'#10 +
      '|     "abc"'#10'|   <!-- abc -->'),
    (Name: 'tests18 32'; Container: '';
      Input: '<!doctype html><frameset></frameset></html><noframes>abc';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <frameset>'#10'|   <noframes>'#10 +
      '|     "abc"'),
    (Name: 'tests18 33'; Container: '';
      Input: '<!doctype html><frameset></frameset></html><noframes>abc</noframes><!--abc-->';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <frameset>'#10'|   <noframes>'#10 +
      '|     "abc"'#10'| <!-- abc -->'),
    (Name: 'tests18 34'; Container: '';
      Input: '<!doctype html><table><tr></tbody><tfoot>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|  ' +
      '     <tbody>'#10'|         <tr>'#10'|       <tfoot>'),
    (Name: 'tests18 35'; Container: '';
      Input: '<!doctype html><table><td><svg></svg>abc<td>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|  ' +
      '     <tbody>'#10'|         <tr>'#10'|           <td>'#10'|             <svg svg>'#10'|             "' +
      'abc"'#10'|           <td>'),
    (Name: 'tests19 1'; Container: '';
      Input: '<!doctype html><math><mn DefinitionUrl="foo">';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'#10 +
      '|       <math mn>'#10'|         definitionURL="foo"'),
    (Name: 'tests19 2'; Container: '';
      Input: '<!doctype html><html></p><!--foo-->';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <!-- foo -->'#10'|   <head>'#10'|   <body>'),
    (Name: 'tests19 3'; Container: '';
      Input: '<!doctype html><head></head></p><!--foo-->';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <!-- foo -->'#10'|   <body>'),
    (Name: 'tests19 4'; Container: '';
      Input: '<!doctype html><body><p><pre>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|     <' +
      'pre>'),
    (Name: 'tests19 5'; Container: '';
      Input: '<!doctype html><body><p><listing>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|     <' +
      'listing>'),
    (Name: 'tests19 6'; Container: '';
      Input: '<!doctype html><p><plaintext>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|     <' +
      'plaintext>'),
    (Name: 'tests19 7'; Container: '';
      Input: '<!doctype html><p><h1>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|     <' +
      'h1>'),
    (Name: 'tests19 8'; Container: '';
      Input: '<!doctype html><isindex type="hidden">';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <isindex>'#10'|' +
      '       type="hidden"'),
    (Name: 'tests19 9'; Container: '';
      Input: '<!doctype html><ruby><p><rp>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <ruby>'#10'|   ' +
      '    <p>'#10'|       <rp>'),
    (Name: 'tests19 10'; Container: '';
      Input: '<!doctype html><ruby><div><span><rp>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <ruby>'#10'|   ' +
      '    <div>'#10'|         <span>'#10'|           <rp>'),
    (Name: 'tests19 11'; Container: '';
      Input: '<!doctype html><ruby><div><p><rp>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <ruby>'#10'|   ' +
      '    <div>'#10'|         <p>'#10'|         <rp>'),
    (Name: 'tests19 12'; Container: '';
      Input: '<!doctype html><ruby><p><rt>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <ruby>'#10'|   ' +
      '    <p>'#10'|       <rt>'),
    (Name: 'tests19 13'; Container: '';
      Input: '<!doctype html><ruby><div><span><rt>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <ruby>'#10'|   ' +
      '    <div>'#10'|         <span>'#10'|           <rt>'),
    (Name: 'tests19 14'; Container: '';
      Input: '<!doctype html><ruby><div><p><rt>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <ruby>'#10'|   ' +
      '    <div>'#10'|         <p>'#10'|         <rt>'),
    (Name: 'tests19 15'; Container: '';
      Input: '<html><ruby>a<rb>b<rt></ruby></html>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <ruby>'#10'|       "a"'#10'|       <r' +
      'b>'#10'|         "b"'#10'|       <rt>'),
    (Name: 'tests19 16'; Container: '';
      Input: '<html><ruby>a<rp>b<rt></ruby></html>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <ruby>'#10'|       "a"'#10'|       <r' +
      'p>'#10'|         "b"'#10'|       <rt>'),
    (Name: 'tests19 17'; Container: '';
      Input: '<html><ruby>a<rt>b<rt></ruby></html>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <ruby>'#10'|       "a"'#10'|       <r' +
      't>'#10'|         "b"'#10'|       <rt>'),
    (Name: 'tests19 18'; Container: '';
      Input: '<html><ruby>a<rtc>b<rt>c<rb>d</ruby></html>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <ruby>'#10'|       "a"'#10'|       <r' +
      'tc>'#10'|         "b"'#10'|         <rt>'#10'|           "c"'#10'|       <rb>'#10'|         "d"'),
    (Name: 'tests19 19'; Container: '';
      Input: '<!doctype html><math/><foo>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'#10 +
      '|     <foo>'),
    (Name: 'tests19 20'; Container: '';
      Input: '<!doctype html><svg/><foo>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|' +
      '     <foo>'),
    (Name: 'tests19 21'; Container: '';
      Input: '<!doctype html><div></body><!--foo-->';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|   <' +
      '!-- foo -->'),
    (Name: 'tests19 22'; Container: '';
      Input: '<!doctype html><h1><div><h3><span></h1>foo';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <h1>'#10'|     ' +
      '  <div>'#10'|         <h3>'#10'|           <span>'#10'|         "foo"'),
    (Name: 'tests19 23'; Container: '';
      Input: '<!doctype html><p></h3>foo';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' "foo"'),
    (Name: 'tests19 24'; Container: '';
      Input: '<!doctype html><h3><li>abc</h2>foo';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <h3>'#10'|     ' +
      '  <li>'#10'|         "abc"'#10'|     "foo"'),
    (Name: 'tests19 25'; Container: '';
      Input: '<!doctype html><table>abc<!--foo-->';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "abc"'#10'|    ' +
      ' <table>'#10'|       <!-- foo -->'),
    (Name: 'tests19 26'; Container: '';
      Input: '<!doctype html><table>  <!--foo-->';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|  ' +
      '     "  "'#10'|       <!-- foo -->'),
    (Name: 'tests19 27'; Container: '';
      Input: '<!doctype html><table> b <!--foo-->';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     " b "'#10'|    ' +
      ' <table>'#10'|       <!-- foo -->'),
    (Name: 'tests19 28'; Container: '';
      Input: '<!doctype html><select><option><option>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'#10'| ' +
      '      <option>'#10'|       <option>'),
    (Name: 'tests19 29'; Container: '';
      Input: '<!doctype html><select><option></optgroup>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'#10'| ' +
      '      <option>'),
    (Name: 'tests19 30'; Container: '';
      Input: '<!doctype html><dd><optgroup><dd>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <dd>'#10'|     ' +
      '  <optgroup>'#10'|     <dd>'),
    (Name: 'tests19 31'; Container: '';
      Input: '<!doctype html><p><math><mi><p><h1>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' <math math>'#10'|         <math mi>'#10'|           <p>'#10'|           <h1>'),
    (Name: 'tests19 32'; Container: '';
      Input: '<!doctype html><p><math><mo><p><h1>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' <math math>'#10'|         <math mo>'#10'|           <p>'#10'|           <h1>'),
    (Name: 'tests19 33'; Container: '';
      Input: '<!doctype html><p><math><mn><p><h1>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' <math math>'#10'|         <math mn>'#10'|           <p>'#10'|           <h1>'),
    (Name: 'tests19 34'; Container: '';
      Input: '<!doctype html><p><math><ms><p><h1>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' <math math>'#10'|         <math ms>'#10'|           <p>'#10'|           <h1>'),
    (Name: 'tests19 35'; Container: '';
      Input: '<!doctype html><p><math><mtext><p><h1>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' <math math>'#10'|         <math mtext>'#10'|           <p>'#10'|           <h1>'),
    (Name: 'tests19 36'; Container: '';
      Input: '<!doctype html><frameset></noframes>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <frameset>'),
    (Name: 'tests19 37'; Container: '';
      Input: '<!doctype html><html c=d><body></html><html a=b>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   a="b"'#10'|   c="d"'#10'|   <head>'#10'|   <bod' +
      'y>'),
    (Name: 'tests19 38'; Container: '';
      Input: '<!doctype html><html c=d><frameset></frameset></html><html a=b>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   a="b"'#10'|   c="d"'#10'|   <head>'#10'|   <fra' +
      'meset>'),
    (Name: 'tests19 39'; Container: '';
      Input: '<!doctype html><html><frameset></frameset></html><!--foo-->';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <frameset>'#10'| <!-- foo -->'),
    (Name: 'tests19 40'; Container: '';
      Input: '<!doctype html><html><frameset></frameset></html>  ';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <frameset>'#10'|   "  "'),
    (Name: 'tests19 41'; Container: '';
      Input: '<!doctype html><html><frameset></frameset></html>abc';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <frameset>'),
    (Name: 'tests19 42'; Container: '';
      Input: '<!doctype html><html><frameset></frameset></html><p>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <frameset>'),
    (Name: 'tests19 43'; Container: '';
      Input: '<!doctype html><html><frameset></frameset></html></p>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <frameset>'),
    (Name: 'tests19 44'; Container: '';
      Input: '<html><frameset></frameset></html><!doctype html>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <frameset>'),
    (Name: 'tests19 45'; Container: '';
      Input: '<!doctype html><body><frameset>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'tests19 46'; Container: '';
      Input: '<!doctype html><p><frameset><frame>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <frameset>'#10'|     <frame>'),
    (Name: 'tests19 47'; Container: '';
      Input: '<!doctype html><p>a<frameset>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' "a"'),
    (Name: 'tests19 48'; Container: '';
      Input: '<!doctype html><p> <frameset><frame>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <frameset>'#10'|     <frame>'),
    (Name: 'tests19 49'; Container: '';
      Input: '<!doctype html><pre><frameset>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <pre>'),
    (Name: 'tests19 50'; Container: '';
      Input: '<!doctype html><listing><frameset>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <listing>'),
    (Name: 'tests19 51'; Container: '';
      Input: '<!doctype html><li><frameset>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <li>'),
    (Name: 'tests19 52'; Container: '';
      Input: '<!doctype html><dd><frameset>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <dd>'),
    (Name: 'tests19 53'; Container: '';
      Input: '<!doctype html><dt><frameset>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <dt>'),
    (Name: 'tests19 54'; Container: '';
      Input: '<!doctype html><button><frameset>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <button>'),
    (Name: 'tests19 55'; Container: '';
      Input: '<!doctype html><applet><frameset>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <applet>'),
    (Name: 'tests19 56'; Container: '';
      Input: '<!doctype html><marquee><frameset>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <marquee>'),
    (Name: 'tests19 57'; Container: '';
      Input: '<!doctype html><object><frameset>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <object>'),
    (Name: 'tests19 58'; Container: '';
      Input: '<!doctype html><table><frameset>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'),
    (Name: 'tests19 59'; Container: '';
      Input: '<!doctype html><area><frameset>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <area>'),
    (Name: 'tests19 60'; Container: '';
      Input: '<!doctype html><basefont><frameset>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <basefont>'#10'|   <frameset>'),
    (Name: 'tests19 61'; Container: '';
      Input: '<!doctype html><bgsound><frameset>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <bgsound>'#10'|   <frameset>'),
    (Name: 'tests19 62'; Container: '';
      Input: '<!doctype html><br><frameset>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <br>'),
    (Name: 'tests19 63'; Container: '';
      Input: '<!doctype html><embed><frameset>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <embed>'),
    (Name: 'tests19 64'; Container: '';
      Input: '<!doctype html><img><frameset>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <img>'),
    (Name: 'tests19 65'; Container: '';
      Input: '<!doctype html><input><frameset>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <input>'),
    (Name: 'tests19 66'; Container: '';
      Input: '<!doctype html><keygen><frameset>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <keygen>'),
    (Name: 'tests19 67'; Container: '';
      Input: '<!doctype html><wbr><frameset>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <wbr>'),
    (Name: 'tests19 68'; Container: '';
      Input: '<!doctype html><hr><frameset>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <hr>'),
    (Name: 'tests19 69'; Container: '';
      Input: '<!doctype html><textarea></textarea><frameset>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <textarea>'),
    (Name: 'tests19 70'; Container: '';
      Input: '<!doctype html><xmp></xmp><frameset>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <xmp>'),
    (Name: 'tests19 71'; Container: '';
      Input: '<!doctype html><iframe></iframe><frameset>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <iframe>'),
    (Name: 'tests19 72'; Container: '';
      Input: '<!doctype html><select></select><frameset>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'),
    (Name: 'tests19 73'; Container: '';
      Input: '<!doctype html><svg></svg><frameset><frame>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <frameset>'#10'|     <frame>'),
    (Name: 'tests19 74'; Container: '';
      Input: '<!doctype html><math></math><frameset><frame>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <frameset>'#10'|     <frame>'),
    (Name: 'tests19 75'; Container: '';
      Input: '<!doctype html><svg><foreignObject><div> <frameset><frame>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <frameset>'#10'|     <frame>'),
    (Name: 'tests19 76'; Container: '';
      Input: '<!doctype html><svg>a</svg><frameset><frame>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|' +
      '       "a"'),
    (Name: 'tests19 77'; Container: '';
      Input: '<!doctype html><svg> </svg><frameset><frame>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <frameset>'#10'|     <frame>'),
    (Name: 'tests19 78'; Container: '';
      Input: '<html>aaa<frameset></frameset>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "aaa"'),
    (Name: 'tests19 79'; Container: '';
      Input: '<html> a <frameset></frameset>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "a "'),
    (Name: 'tests19 80'; Container: '';
      Input: '<!doctype html><div><frameset>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <frameset>'),
    (Name: 'tests19 81'; Container: '';
      Input: '<!doctype html><div><body><frameset>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'),
    (Name: 'tests19 82'; Container: '';
      Input: '<!doctype html><p><math></p>a';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' <math math>'#10'|     "a"'),
    (Name: 'tests19 83'; Container: '';
      Input: '<!doctype html><p><math><mn><span></p>a';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' <math math>'#10'|         <math mn>'#10'|           <span>'#10'|             <p>'#10'|             ' +
      '"a"'),
    (Name: 'tests19 84'; Container: '';
      Input: '<!doctype html><math></html>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'),
    (Name: 'tests19 85'; Container: '';
      Input: '<!doctype html><meta charset="ascii">';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <meta>'#10'|       charset="as' +
      'cii"'#10'|   <body>'),
    (Name: 'tests19 86'; Container: '';
      Input: '<!doctype html><meta http-equiv="content-type" content="text/html;charset=ascii">';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <meta>'#10'|       content="te' +
      'xt/html;charset=ascii"'#10'|       http-equiv="content-type"'#10'|   <body>'),
    (Name: 'tests19 87'; Container: '';
      Input: '<!doctype html><head><!--aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa' +
      'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa' +
      'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa' +
      'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa' +
      'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa' +
      'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa--><meta charset="utf8">';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <!-- aaaaaaaaaaaaaaaaaaaaaaaaa' +
      'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa' +
      'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa' +
      'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa' +
      'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa' +
      'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa -->'#10'|   ' +
      '  <meta>'#10'|       charset="utf8"'#10'|   <body>'),
    (Name: 'tests19 88'; Container: '';
      Input: '<!doctype html><html a=b><head></head><html c=d>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   a="b"'#10'|   c="d"'#10'|   <head>'#10'|   <bod' +
      'y>'),
    (Name: 'tests19 89'; Container: '';
      Input: '<!doctype html><image/>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <img>'),
    (Name: 'tests19 90'; Container: '';
      Input: '<!doctype html>a<i>b<table>c<b>d</i>e</b>f';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "a"'#10'|     <' +
      'i>'#10'|       "bc"'#10'|       <b>'#10'|         "de"'#10'|       "f"'#10'|       <table>'),
    (Name: 'tests19 91'; Container: '';
      Input: '<!doctype html><table><i>a<b>b<div>c<a>d</i>e</b>f';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <i>'#10'|      ' +
      ' "a"'#10'|       <b>'#10'|         "b"'#10'|     <b>'#10'|     <div>'#10'|       <b>'#10'|         <' +
      'i>'#10'|           "c"'#10'|           <a>'#10'|             "d"'#10'|         <a>'#10'|           "' +
      'e"'#10'|       <a>'#10'|         "f"'#10'|     <table>'),
    (Name: 'tests19 92'; Container: '';
      Input: '<!doctype html><i>a<b>b<div>c<a>d</i>e</b>f';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <i>'#10'|      ' +
      ' "a"'#10'|       <b>'#10'|         "b"'#10'|     <b>'#10'|     <div>'#10'|       <b>'#10'|         <' +
      'i>'#10'|           "c"'#10'|           <a>'#10'|             "d"'#10'|         <a>'#10'|           "' +
      'e"'#10'|       <a>'#10'|         "f"'),
    (Name: 'tests19 93'; Container: '';
      Input: '<!doctype html><table><i>a<b>b<div>c</i>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <i>'#10'|      ' +
      ' "a"'#10'|       <b>'#10'|         "b"'#10'|     <b>'#10'|       <div>'#10'|         <i>'#10'|      ' +
      '     "c"'#10'|     <table>'),
    (Name: 'tests19 94'; Container: '';
      Input: '<!doctype html><table><i>a<div>b<tr>c<b>d</i>e';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <i>'#10'|      ' +
      ' "a"'#10'|       <div>'#10'|         "b"'#10'|     <i>'#10'|       "c"'#10'|       <b>'#10'|        ' +
      ' "d"'#10'|     <b>'#10'|       "e"'#10'|     <table>'#10'|       <tbody>'#10'|         <tr>'),
    (Name: 'tests19 95'; Container: '';
      Input: '<!doctype html><table><td><table><i>a<div>b<b>c</i>d';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|  ' +
      '     <tbody>'#10'|         <tr>'#10'|           <td>'#10'|             <i>'#10'|               "a"'#10 +
      '|             <div>'#10'|               <i>'#10'|                 "b"'#10'|                 <b>'#10'|' +
      '                   "c"'#10'|               <b>'#10'|                 "d"'#10'|             <table>'),
    (Name: 'tests19 96'; Container: '';
      Input: '<!doctype html><body><bgsound>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <bgsound>'),
    (Name: 'tests19 97'; Container: '';
      Input: '<!doctype html><body><basefont>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <basefont>'),
    (Name: 'tests19 98'; Container: '';
      Input: '<!doctype html><a><b></a><basefont>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <a>'#10'|      ' +
      ' <b>'#10'|     <basefont>'),
    (Name: 'tests19 99'; Container: '';
      Input: '<!doctype html><a><b></a><bgsound>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <a>'#10'|      ' +
      ' <b>'#10'|     <bgsound>'),
    (Name: 'tests19 100'; Container: '';
      Input: '<!doctype html><figcaption><article></figcaption>a';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <figcaption>'#10 +
      '|       <article>'#10'|     "a"'),
    (Name: 'tests19 101'; Container: '';
      Input: '<!doctype html><summary><article></summary>a';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <summary>'#10'|' +
      '       <article>'#10'|     "a"'),
    (Name: 'tests19 102'; Container: '';
      Input: '<!doctype html><p><a><plaintext>b';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' <a>'#10'|     <plaintext>'#10'|       <a>'#10'|         "b"'),
    (Name: 'tests19 103'; Container: '';
      Input: '<!DOCTYPE html><div>a<a></div>b<p>c</p>d';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|    ' +
      '   "a"'#10'|       <a>'#10'|     <a>'#10'|       "b"'#10'|       <p>'#10'|         "c"'#10'|       "' +
      'd"'),
    (Name: 'tests2 1'; Container: '';
      Input: '<!DOCTYPE html>Test';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "Test"'),
    (Name: 'tests2 2'; Container: '';
      Input: '<textarea>test</div>test';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <textarea>'#10'|       "test</div>tes' +
      't"'),
    (Name: 'tests2 3'; Container: '';
      Input: '<table><td>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <tbody>'#10'|    ' +
      '     <tr>'#10'|           <td>'),
    (Name: 'tests2 4'; Container: '';
      Input: '<table><td>test</tbody></table>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <tbody>'#10'|    ' +
      '     <tr>'#10'|           <td>'#10'|             "test"'),
    (Name: 'tests2 5'; Container: '';
      Input: '<frame>test';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "test"'),
    (Name: 'tests2 6'; Container: '';
      Input: '<!DOCTYPE html><frameset>test';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <frameset>'),
    (Name: 'tests2 7'; Container: '';
      Input: '<!DOCTYPE html><frameset> te st';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <frameset>'#10'|     "  "'),
    (Name: 'tests2 8'; Container: '';
      Input: '<!DOCTYPE html><frameset></frameset> te st';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <frameset>'#10'|   "  "'),
    (Name: 'tests2 9'; Container: '';
      Input: '<!DOCTYPE html><frameset><!DOCTYPE html>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <frameset>'),
    (Name: 'tests2 10'; Container: '';
      Input: '<!DOCTYPE html><font><p><b>test</font>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <font>'#10'|   ' +
      '  <p>'#10'|       <font>'#10'|         <b>'#10'|           "test"'),
    (Name: 'tests2 11'; Container: '';
      Input: '<!DOCTYPE html><dt><div><dd>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <dt>'#10'|     ' +
      '  <div>'#10'|     <dd>'),
    (Name: 'tests2 12'; Container: '';
      Input: '<script></x';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "</x"'#10'|   <body>'),
    (Name: 'tests2 13'; Container: '';
      Input: '<table><plaintext><td>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <plaintext>'#10'|       "<td>"'#10'| ' +
      '    <table>'),
    (Name: 'tests2 14'; Container: '';
      Input: '<plaintext></plaintext>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <plaintext>'#10'|       "</plaintext>' +
      '"'),
    (Name: 'tests2 15'; Container: '';
      Input: '<!DOCTYPE html><table><tr>TEST';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "TEST"'#10'|   ' +
      '  <table>'#10'|       <tbody>'#10'|         <tr>'),
    (Name: 'tests2 16'; Container: '';
      Input: '<!DOCTYPE html><body t1=1><body t2=2><body t3=3 t4=4>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     t1="1"'#10'|   ' +
      '  t2="2"'#10'|     t3="3"'#10'|     t4="4"'),
    (Name: 'tests2 17'; Container: '';
      Input: '</b test';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'tests2 18'; Container: '';
      Input: '<!DOCTYPE html></b test<b &=&amp>X';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "X"'),
    (Name: 'tests2 19'; Container: '';
      Input: '<!doctypehtml><scrIPt type=text/x-foobar;baz>X</SCRipt';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       type="tex' +
      't/x-foobar;baz"'#10'|       "X</SCRipt"'#10'|   <body>'),
    (Name: 'tests2 20'; Container: '';
      Input: '&';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "&"'),
    (Name: 'tests2 21'; Container: '';
      Input: '&#';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "&#"'),
    (Name: 'tests2 22'; Container: '';
      Input: '&#X';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "&#X"'),
    (Name: 'tests2 23'; Container: '';
      Input: '&#x';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "&#x"'),
    (Name: 'tests2 24'; Container: '';
      Input: '&#45';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "-"'),
    (Name: 'tests2 25'; Container: '';
      Input: '&x-test';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "&x-test"'),
    (Name: 'tests2 26'; Container: '';
      Input: '<!doctypehtml><p><li>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|     <' +
      'li>'),
    (Name: 'tests2 27'; Container: '';
      Input: '<!doctypehtml><p><dt>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|     <' +
      'dt>'),
    (Name: 'tests2 28'; Container: '';
      Input: '<!doctypehtml><p><dd>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|     <' +
      'dd>'),
    (Name: 'tests2 29'; Container: '';
      Input: '<!doctypehtml><p><form>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|     <' +
      'form>'),
    (Name: 'tests2 30'; Container: '';
      Input: '<!DOCTYPE html><p></P>X';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|     "' +
      'X"'),
    (Name: 'tests2 31'; Container: '';
      Input: '&AMP';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "&"'),
    (Name: 'tests2 32'; Container: '';
      Input: '&AMp;';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "&AMp;"'),
    (Name: 'tests2 33'; Container: '';
      Input: '<!DOCTYPE html><html><head></head><body><thisISasillyTESTelementNameToMakeSureCrazyTagNamesArePARSED' +
      'correctLY>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <thisisasillyte' +
      'stelementnametomakesurecrazytagnamesareparsedcorrectly>'),
    (Name: 'tests2 34'; Container: '';
      Input: '<!DOCTYPE html>X</body>X';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "XX"'),
    (Name: 'tests2 35'; Container: '';
      Input: '<!DOCTYPE html><!-- X';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <!--  X -->'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'tests2 36'; Container: '';
      Input: '<!DOCTYPE html><table><caption>test TEST</caption><td>test';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|  ' +
      '     <caption>'#10'|         "test TEST"'#10'|       <tbody>'#10'|         <tr>'#10'|           <td>' +
      #10'|             "test"'),
    (Name: 'tests2 37'; Container: '';
      Input: '<!DOCTYPE html><select><option><optgroup>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'#10'| ' +
      '      <option>'#10'|       <optgroup>'),
    (Name: 'tests2 38'; Container: '';
      Input: '<!DOCTYPE html><select><optgroup><option></optgroup><option><select><option>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'#10'| ' +
      '      <optgroup>'#10'|         <option>'#10'|       <option>'#10'|     <option>'),
    (Name: 'tests2 39'; Container: '';
      Input: '<!DOCTYPE html><select><optgroup><option><optgroup>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'#10'| ' +
      '      <optgroup>'#10'|         <option>'#10'|       <optgroup>'),
    (Name: 'tests2 40'; Container: '';
      Input: '<!DOCTYPE html><datalist><option>foo</datalist>bar';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <datalist>'#10'|' +
      '       <option>'#10'|         "foo"'#10'|     "bar"'),
    (Name: 'tests2 41'; Container: '';
      Input: '<!DOCTYPE html><font><input><input></font>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <font>'#10'|   ' +
      '    <input>'#10'|       <input>'),
    (Name: 'tests2 42'; Container: '';
      Input: '<!DOCTYPE html><!-- XXX - XXX -->';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <!--  XXX - XXX  -->'#10'| <html>'#10'|   <head>'#10'|   <body' +
      '>'),
    (Name: 'tests2 43'; Container: '';
      Input: '<!DOCTYPE html><!-- XXX - XXX';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <!--  XXX - XXX -->'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'tests2 44'; Container: '';
      Input: '<!DOCTYPE html><!-- XXX - XXX - XXX -->';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <!--  XXX - XXX - XXX  -->'#10'| <html>'#10'|   <head>'#10'|  ' +
      ' <body>'),
    (Name: 'tests2 45'; Container: '';
      Input: '<!DOCTYPE html> <!DOCTYPE html>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'tests2 46'; Container: '';
      Input: 'test'#10'test';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "test'#10'test"'),
    (Name: 'tests2 47'; Container: '';
      Input: '<!DOCTYPE html><body><title>test</body></title>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <title>'#10'|  ' +
      '     "test</body>"'),
    (Name: 'tests2 48'; Container: '';
      Input: '<!DOCTYPE html><body><title>X</title><meta name=z><link rel=foo><style>'#10'x { content:"</style" } ' +
      '</style>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <title>'#10'|  ' +
      '     "X"'#10'|     <meta>'#10'|       name="z"'#10'|     <link>'#10'|       rel="foo"'#10'|     <sty' +
      'le>'#10'|       "'#10'x { content:"</style" } "'),
    (Name: 'tests2 49'; Container: '';
      Input: '<!DOCTYPE html><select><optgroup></optgroup></select>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'#10'| ' +
      '      <optgroup>'),
    (Name: 'tests2 50'; Container: '';
      Input: ' '#10' ';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'tests2 51'; Container: '';
      Input: '<!DOCTYPE html>  <html>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'tests2 52'; Container: '';
      Input: '<!DOCTYPE html><script>'#10'</script>  <title>x</title>  </head>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       "'#10'"'#10 +
      '|     "  "'#10'|     <title>'#10'|       "x"'#10'|     "  "'#10'|   <body>'),
    (Name: 'tests2 53'; Container: '';
      Input: '<!DOCTYPE html><html><body><html id=x>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   id="x"'#10'|   <head>'#10'|   <body>'),
    (Name: 'tests2 54'; Container: '';
      Input: '<!DOCTYPE html>X</body><html id="x">';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   id="x"'#10'|   <head>'#10'|   <body>'#10'|     ' +
      '"X"'),
    (Name: 'tests2 55'; Container: '';
      Input: '<!DOCTYPE html><head><html id=x>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   id="x"'#10'|   <head>'#10'|   <body>'),
    (Name: 'tests2 56'; Container: '';
      Input: '<!DOCTYPE html>X</html>X';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "XX"'),
    (Name: 'tests2 57'; Container: '';
      Input: '<!DOCTYPE html>X</html> ';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "X "'),
    (Name: 'tests2 58'; Container: '';
      Input: '<!DOCTYPE html>X</html><p>X';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "X"'#10'|     <' +
      'p>'#10'|       "X"'),
    (Name: 'tests2 59'; Container: '';
      Input: '<!DOCTYPE html>X<p/x/y/z>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "X"'#10'|     <' +
      'p>'#10'|       x=""'#10'|       y=""'#10'|       z=""'),
    (Name: 'tests2 60'; Container: '';
      Input: '<!DOCTYPE html><!--x--';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <!-- x -->'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'tests2 61'; Container: '';
      Input: '<!DOCTYPE html><table><tr><td></p></table>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|  ' +
      '     <tbody>'#10'|         <tr>'#10'|           <td>'#10'|             <p>'),
    (Name: 'tests2 62'; Container: '';
      Input: '<!DOCTYPE <!DOCTYPE HTML>><!--<!--x-->-->';
      Tree: '#document'#10'| <!DOCTYPE <!doctype>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     ">"'#10'| ' +
      '    <!-- <!--x -->'#10'|     "-->"'),
    (Name: 'tests2 63'; Container: '';
      Input: '<!doctype html><div><form></form><div></div></div>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|    ' +
      '   <form>'#10'|       <div>'),
    (Name: 'tests20 1'; Container: '';
      Input: '<!doctype html><p><button><button>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' <button>'#10'|       <button>'),
    (Name: 'tests20 2'; Container: '';
      Input: '<!doctype html><p><button><address>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' <button>'#10'|         <address>'),
    (Name: 'tests20 3'; Container: '';
      Input: '<!doctype html><p><button><article>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' <button>'#10'|         <article>'),
    (Name: 'tests20 4'; Container: '';
      Input: '<!doctype html><p><button><aside>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' <button>'#10'|         <aside>'),
    (Name: 'tests20 5'; Container: '';
      Input: '<!doctype html><p><button><blockquote>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' <button>'#10'|         <blockquote>'),
    (Name: 'tests20 6'; Container: '';
      Input: '<!doctype html><p><button><center>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' <button>'#10'|         <center>'),
    (Name: 'tests20 7'; Container: '';
      Input: '<!doctype html><p><button><details>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' <button>'#10'|         <details>'),
    (Name: 'tests20 8'; Container: '';
      Input: '<!doctype html><p><button><dialog>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' <button>'#10'|         <dialog>'),
    (Name: 'tests20 9'; Container: '';
      Input: '<!doctype html><p><button><dir>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' <button>'#10'|         <dir>'),
    (Name: 'tests20 10'; Container: '';
      Input: '<!doctype html><p><button><div>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' <button>'#10'|         <div>'),
    (Name: 'tests20 11'; Container: '';
      Input: '<!doctype html><p><button><dl>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' <button>'#10'|         <dl>'),
    (Name: 'tests20 12'; Container: '';
      Input: '<!doctype html><p><button><fieldset>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' <button>'#10'|         <fieldset>'),
    (Name: 'tests20 13'; Container: '';
      Input: '<!doctype html><p><button><figcaption>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' <button>'#10'|         <figcaption>'),
    (Name: 'tests20 14'; Container: '';
      Input: '<!doctype html><p><button><figure>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' <button>'#10'|         <figure>'),
    (Name: 'tests20 15'; Container: '';
      Input: '<!doctype html><p><button><footer>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' <button>'#10'|         <footer>'),
    (Name: 'tests20 16'; Container: '';
      Input: '<!doctype html><p><button><header>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' <button>'#10'|         <header>'),
    (Name: 'tests20 17'; Container: '';
      Input: '<!doctype html><p><button><hgroup>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' <button>'#10'|         <hgroup>'),
    (Name: 'tests20 18'; Container: '';
      Input: '<!doctype html><p><button><main>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' <button>'#10'|         <main>'),
    (Name: 'tests20 19'; Container: '';
      Input: '<!doctype html><p><button><menu>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' <button>'#10'|         <menu>'),
    (Name: 'tests20 20'; Container: '';
      Input: '<!doctype html><p><button><nav>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' <button>'#10'|         <nav>'),
    (Name: 'tests20 21'; Container: '';
      Input: '<!doctype html><p><button><ol>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' <button>'#10'|         <ol>'),
    (Name: 'tests20 22'; Container: '';
      Input: '<!doctype html><p><button><p>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' <button>'#10'|         <p>'),
    (Name: 'tests20 23'; Container: '';
      Input: '<!doctype html><p><button><search>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' <button>'#10'|         <search>'),
    (Name: 'tests20 24'; Container: '';
      Input: '<!doctype html><p><button><section>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' <button>'#10'|         <section>'),
    (Name: 'tests20 25'; Container: '';
      Input: '<!doctype html><p><button><summary>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' <button>'#10'|         <summary>'),
    (Name: 'tests20 26'; Container: '';
      Input: '<!doctype html><p><button><ul>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' <button>'#10'|         <ul>'),
    (Name: 'tests20 27'; Container: '';
      Input: '<!doctype html><p><button><h1>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' <button>'#10'|         <h1>'),
    (Name: 'tests20 28'; Container: '';
      Input: '<!doctype html><p><button><h6>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' <button>'#10'|         <h6>'),
    (Name: 'tests20 29'; Container: '';
      Input: '<!doctype html><p><button><listing>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' <button>'#10'|         <listing>'),
    (Name: 'tests20 30'; Container: '';
      Input: '<!doctype html><p><button><pre>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' <button>'#10'|         <pre>'),
    (Name: 'tests20 31'; Container: '';
      Input: '<!doctype html><p><button><form>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' <button>'#10'|         <form>'),
    (Name: 'tests20 32'; Container: '';
      Input: '<!doctype html><p><button><li>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' <button>'#10'|         <li>'),
    (Name: 'tests20 33'; Container: '';
      Input: '<!doctype html><p><button><dd>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' <button>'#10'|         <dd>'),
    (Name: 'tests20 34'; Container: '';
      Input: '<!doctype html><p><button><dt>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' <button>'#10'|         <dt>'),
    (Name: 'tests20 35'; Container: '';
      Input: '<!doctype html><p><button><plaintext>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' <button>'#10'|         <plaintext>'),
    (Name: 'tests20 36'; Container: '';
      Input: '<!doctype html><p><button><table>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' <button>'#10'|         <table>'),
    (Name: 'tests20 37'; Container: '';
      Input: '<!doctype html><p><button><hr>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' <button>'#10'|         <hr>'),
    (Name: 'tests20 38'; Container: '';
      Input: '<!doctype html><p><button><xmp>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' <button>'#10'|         <xmp>'),
    (Name: 'tests20 39'; Container: '';
      Input: '<!doctype html><p><button></p>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' <button>'#10'|         <p>'),
    (Name: 'tests20 40'; Container: '';
      Input: '<!doctype html><button><p></button>x';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <button>'#10'| ' +
      '      <p>'#10'|     "x"'),
    (Name: 'tests20 41'; Container: '';
      Input: '<!doctype html><address><button></address>a';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <address>'#10'|' +
      '       <button>'#10'|     "a"'),
    (Name: 'tests20 42'; Container: '';
      Input: '<p><table></p>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|       <p>'#10'|       <tabl' +
      'e>'),
    (Name: 'tests20 43'; Container: '';
      Input: '<!doctype html><svg>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'),
    (Name: 'tests20 44'; Container: '';
      Input: '<!doctype html><p><figcaption>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|     <' +
      'figcaption>'),
    (Name: 'tests20 45'; Container: '';
      Input: '<!doctype html><p><summary>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|     <' +
      'summary>'),
    (Name: 'tests20 46'; Container: '';
      Input: '<!doctype html><form><table><form>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <form>'#10'|   ' +
      '    <table>'),
    (Name: 'tests20 47'; Container: '';
      Input: '<!doctype html><table><form><form>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|  ' +
      '     <form>'),
    (Name: 'tests20 48'; Container: '';
      Input: '<!doctype html><table><form></table><form>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|  ' +
      '     <form>'),
    (Name: 'tests20 49'; Container: '';
      Input: '<!doctype html><svg><foreignObject><p>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|' +
      '       <svg foreignObject>'#10'|         <p>'),
    (Name: 'tests20 50'; Container: '';
      Input: '<!doctype html><svg><title>abc';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|' +
      '       <svg title>'#10'|         "abc"'),
    (Name: 'tests20 51'; Container: '';
      Input: '<option><span><option>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <option>'#10'|       <span>'#10'|    ' +
      '     <option>'),
    (Name: 'tests20 52'; Container: '';
      Input: '<option><option>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <option>'#10'|     <option>'),
    (Name: 'tests20 53'; Container: '';
      Input: '<math><annotation-xml><div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'#10'|       <math annotat' +
      'ion-xml>'#10'|     <div>'),
    (Name: 'tests20 54'; Container: '';
      Input: '<math><annotation-xml encoding="application/svg+xml"><div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'#10'|       <math annotat' +
      'ion-xml>'#10'|         encoding="application/svg+xml"'#10'|     <div>'),
    (Name: 'tests20 55'; Container: '';
      Input: '<math><annotation-xml encoding="application/xhtml+xml"><div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'#10'|       <math annotat' +
      'ion-xml>'#10'|         encoding="application/xhtml+xml"'#10'|         <div>'),
    (Name: 'tests20 56'; Container: '';
      Input: '<math><annotation-xml encoding="aPPlication/xhtmL+xMl"><div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'#10'|       <math annotat' +
      'ion-xml>'#10'|         encoding="aPPlication/xhtmL+xMl"'#10'|         <div>'),
    (Name: 'tests20 57'; Container: '';
      Input: '<math><annotation-xml encoding="text/html"><div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'#10'|       <math annotat' +
      'ion-xml>'#10'|         encoding="text/html"'#10'|         <div>'),
    (Name: 'tests20 58'; Container: '';
      Input: '<math><annotation-xml encoding="Text/htmL"><div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'#10'|       <math annotat' +
      'ion-xml>'#10'|         encoding="Text/htmL"'#10'|         <div>'),
    (Name: 'tests20 59'; Container: '';
      Input: '<math><annotation-xml encoding=" text/html "><div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'#10'|       <math annotat' +
      'ion-xml>'#10'|         encoding=" text/html "'#10'|     <div>'),
    (Name: 'tests20 60'; Container: '';
      Input: '<math><annotation-xml> </annotation-xml>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'#10'|       <math annotat' +
      'ion-xml>'#10'|         " "'),
    (Name: 'tests20 61'; Container: '';
      Input: '<math><annotation-xml>c</annotation-xml>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'#10'|       <math annotat' +
      'ion-xml>'#10'|         "c"'),
    (Name: 'tests20 62'; Container: '';
      Input: '<math><annotation-xml><!--foo-->';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'#10'|       <math annotat' +
      'ion-xml>'#10'|         <!-- foo -->'),
    (Name: 'tests20 63'; Container: '';
      Input: '<math><annotation-xml></svg>x';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'#10'|       <math annotat' +
      'ion-xml>'#10'|         "x"'),
    (Name: 'tests20 64'; Container: '';
      Input: '<math><annotation-xml><svg>x';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'#10'|       <math annotat' +
      'ion-xml>'#10'|         <svg svg>'#10'|           "x"'),
    (Name: 'tests21 1'; Container: '';
      Input: '<svg><![CDATA[foo]]>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|       "foo"'),
    (Name: 'tests21 2'; Container: '';
      Input: '<math><![CDATA[foo]]>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'#10'|       "foo"'),
    (Name: 'tests21 3'; Container: '';
      Input: '<div><![CDATA[foo]]>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       <!-- [CDATA[foo]] -' +
      '->'),
    (Name: 'tests21 4'; Container: '';
      Input: '<svg><![CDATA[foo';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|       "foo"'),
    (Name: 'tests21 5'; Container: '';
      Input: '<svg><![CDATA[';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'),
    (Name: 'tests21 6'; Container: '';
      Input: '<svg><![CDATA[]]>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'),
    (Name: 'tests21 7'; Container: '';
      Input: '<svg><![CDATA[]] >]]>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|       "]] >"'),
    (Name: 'tests21 8'; Container: '';
      Input: '<svg><![CDATA[]]';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|       "]]"'),
    (Name: 'tests21 9'; Container: '';
      Input: '<svg><![CDATA[]';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|       "]"'),
    (Name: 'tests21 10'; Container: '';
      Input: '<svg><![CDATA[]>a';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|       "]>a"'),
    (Name: 'tests21 11'; Container: '';
      Input: '<!DOCTYPE html><svg><![CDATA[foo]]]>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|' +
      '       "foo]"'),
    (Name: 'tests21 12'; Container: '';
      Input: '<!DOCTYPE html><svg><![CDATA[foo]]]]>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|' +
      '       "foo]]"'),
    (Name: 'tests21 13'; Container: '';
      Input: '<!DOCTYPE html><svg><![CDATA[foo]]]]]>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|' +
      '       "foo]]]"'),
    (Name: 'tests21 14'; Container: '';
      Input: '<svg><foreignObject><div><![CDATA[foo]]>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|       <svg foreignObj' +
      'ect>'#10'|         <div>'#10'|           <!-- [CDATA[foo]] -->'),
    (Name: 'tests21 15'; Container: '';
      Input: '<svg><![CDATA[<svg>]]>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|       "<svg>"'),
    (Name: 'tests21 16'; Container: '';
      Input: '<svg><![CDATA[</svg>a]]>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|       "</svg>a"'),
    (Name: 'tests21 17'; Container: '';
      Input: '<svg><![CDATA[<svg>a';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|       "<svg>a"'),
    (Name: 'tests21 18'; Container: '';
      Input: '<svg><![CDATA[</svg>a';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|       "</svg>a"'),
    (Name: 'tests21 19'; Container: '';
      Input: '<svg><![CDATA[<svg>]]><path>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|       "<svg>"'#10'|  ' +
      '     <svg path>'),
    (Name: 'tests21 20'; Container: '';
      Input: '<svg><![CDATA[<svg>]]></path>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|       "<svg>"'),
    (Name: 'tests21 21'; Container: '';
      Input: '<svg><![CDATA[<svg>]]><!--path-->';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|       "<svg>"'#10'|  ' +
      '     <!-- path -->'),
    (Name: 'tests21 22'; Container: '';
      Input: '<svg><![CDATA[<svg>]]>path';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|       "<svg>path"'),
    (Name: 'tests21 23'; Container: '';
      Input: '<svg><![CDATA[<!--svg-->]]>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|       "<!--svg-->"'),
    (Name: 'tests22 1'; Container: '';
      Input: '<a><b><big><em><strong><div>X</a>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <a>'#10'|       <b>'#10'|         <bi' +
      'g>'#10'|           <em>'#10'|             <strong>'#10'|     <big>'#10'|       <em>'#10'|         <s' +
      'trong>'#10'|           <div>'#10'|             <a>'#10'|               "X"'),
    (Name: 'tests22 2'; Container: '';
      Input: '<a><b><div id=1><div id=2><div id=3><div id=4><div id=5><div id=6><div id=7><div id=8>A</a>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <a>'#10'|       <b>'#10'|     <b>'#10 +
      '|       <div>'#10'|         id="1"'#10'|         <a>'#10'|         <div>'#10'|           id="2"'#10'|' +
      '           <a>'#10'|           <div>'#10'|             id="3"'#10'|             <a>'#10'|           ' +
      '  <div>'#10'|               id="4"'#10'|               <a>'#10'|               <div>'#10'|          ' +
      '       id="5"'#10'|                 <a>'#10'|                 <div>'#10'|                   id="6"'#10 +
      '|                   <a>'#10'|                   <div>'#10'|                     id="7"'#10'|        ' +
      '             <a>'#10'|                     <div>'#10'|                       id="8"'#10'|           ' +
      '            <a>'#10'|                         "A"'),
    (Name: 'tests22 3'; Container: '';
      Input: '<a><b><div id=1><div id=2><div id=3><div id=4><div id=5><div id=6><div id=7><div id=8><div id=9>A</a' +
      '>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <a>'#10'|       <b>'#10'|     <b>'#10 +
      '|       <div>'#10'|         id="1"'#10'|         <a>'#10'|         <div>'#10'|           id="2"'#10'|' +
      '           <a>'#10'|           <div>'#10'|             id="3"'#10'|             <a>'#10'|           ' +
      '  <div>'#10'|               id="4"'#10'|               <a>'#10'|               <div>'#10'|          ' +
      '       id="5"'#10'|                 <a>'#10'|                 <div>'#10'|                   id="6"'#10 +
      '|                   <a>'#10'|                   <div>'#10'|                     id="7"'#10'|        ' +
      '             <a>'#10'|                     <div>'#10'|                       id="8"'#10'|           ' +
      '            <a>'#10'|                         <div>'#10'|                           id="9"'#10'|    ' +
      '                       "A"'),
    (Name: 'tests22 4'; Container: '';
      Input: '<a><b><div id=1><div id=2><div id=3><div id=4><div id=5><div id=6><div id=7><div id=8><div id=9><div' +
      ' id=10>A</a>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <a>'#10'|       <b>'#10'|     <b>'#10 +
      '|       <div>'#10'|         id="1"'#10'|         <a>'#10'|         <div>'#10'|           id="2"'#10'|' +
      '           <a>'#10'|           <div>'#10'|             id="3"'#10'|             <a>'#10'|           ' +
      '  <div>'#10'|               id="4"'#10'|               <a>'#10'|               <div>'#10'|          ' +
      '       id="5"'#10'|                 <a>'#10'|                 <div>'#10'|                   id="6"'#10 +
      '|                   <a>'#10'|                   <div>'#10'|                     id="7"'#10'|        ' +
      '             <a>'#10'|                     <div>'#10'|                       id="8"'#10'|           ' +
      '            <a>'#10'|                         <div>'#10'|                           id="9"'#10'|    ' +
      '                       <div>'#10'|                             id="10"'#10'|                        ' +
      '     "A"'),
    (Name: 'tests22 5'; Container: '';
      Input: '<cite><b><cite><i><cite><i><cite><i><div>X</b>TEST';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <cite>'#10'|       <b>'#10'|         ' +
      '<cite>'#10'|           <i>'#10'|             <cite>'#10'|               <i>'#10'|                 <c' +
      'ite>'#10'|                   <i>'#10'|       <i>'#10'|         <i>'#10'|           <div>'#10'|      ' +
      '       <b>'#10'|               "X"'#10'|             "TEST"'),
    (Name: 'tests23 1'; Container: '';
      Input: '<p><font size=4><font color=red><font size=4><font size=4><font size=4><font size=4><font size=4><fo' +
      'nt color=red><p>X';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|       <font>'#10'|         ' +
      'size="4"'#10'|         <font>'#10'|           color="red"'#10'|           <font>'#10'|             s' +
      'ize="4"'#10'|             <font>'#10'|               size="4"'#10'|               <font>'#10'|      ' +
      '           size="4"'#10'|                 <font>'#10'|                   size="4"'#10'|             ' +
      '      <font>'#10'|                     size="4"'#10'|                     <font>'#10'|              ' +
      '         color="red"'#10'|     <p>'#10'|       <font>'#10'|         color="red"'#10'|         <font>' +
      #10'|           size="4"'#10'|           <font>'#10'|             size="4"'#10'|             <font>'#10 +
      '|               size="4"'#10'|               <font>'#10'|                 color="red"'#10'|         ' +
      '        "X"'),
    (Name: 'tests23 2'; Container: '';
      Input: '<p><font size=4><font size=4><font size=4><font size=4><p>X';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|       <font>'#10'|         ' +
      'size="4"'#10'|         <font>'#10'|           size="4"'#10'|           <font>'#10'|             size' +
      '="4"'#10'|             <font>'#10'|               size="4"'#10'|     <p>'#10'|       <font>'#10'|   ' +
      '      size="4"'#10'|         <font>'#10'|           size="4"'#10'|           <font>'#10'|           ' +
      '  size="4"'#10'|             "X"'),
    (Name: 'tests23 3'; Container: '';
      Input: '<p><font size=4><font size=4><font size=4><font size="5"><font size=4><p>X';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|       <font>'#10'|         ' +
      'size="4"'#10'|         <font>'#10'|           size="4"'#10'|           <font>'#10'|             size' +
      '="4"'#10'|             <font>'#10'|               size="5"'#10'|               <font>'#10'|         ' +
      '        size="4"'#10'|     <p>'#10'|       <font>'#10'|         size="4"'#10'|         <font>'#10'| ' +
      '          size="4"'#10'|           <font>'#10'|             size="5"'#10'|             <font>'#10'| ' +
      '              size="4"'#10'|               "X"'),
    (Name: 'tests23 4'; Container: '';
      Input: '<p><font size=4 id=a><font size=4 id=b><font size=4><font size=4><p>X';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|       <font>'#10'|         ' +
      'id="a"'#10'|         size="4"'#10'|         <font>'#10'|           id="b"'#10'|           size="4"'#10 +
      '|           <font>'#10'|             size="4"'#10'|             <font>'#10'|               size="4"'#10 +
      '|     <p>'#10'|       <font>'#10'|         id="a"'#10'|         size="4"'#10'|         <font>'#10'| ' +
      '          id="b"'#10'|           size="4"'#10'|           <font>'#10'|             size="4"'#10'|   ' +
      '          <font>'#10'|               size="4"'#10'|               "X"'),
    (Name: 'tests23 5'; Container: '';
      Input: '<p><b id=a><b id=a><b id=a><b><object><b id=a><b id=a>X</object><p>Y';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|       <b>'#10'|         id=' +
      '"a"'#10'|         <b>'#10'|           id="a"'#10'|           <b>'#10'|             id="a"'#10'|     ' +
      '        <b>'#10'|               <object>'#10'|                 <b>'#10'|                   id="a"'#10 +
      '|                   <b>'#10'|                     id="a"'#10'|                     "X"'#10'|     <p>' +
      #10'|       <b>'#10'|         id="a"'#10'|         <b>'#10'|           id="a"'#10'|           <b>'#10 +
      '|             id="a"'#10'|             <b>'#10'|               "Y"'),
    (Name: 'tests24 1'; Container: '';
      Input: '<!DOCTYPE html>&NotEqualTilde;';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "'#226#137#130#204 +
      #184'"'),
    (Name: 'tests24 2'; Container: '';
      Input: '<!DOCTYPE html>&NotEqualTilde;A';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "'#226#137#130#204 +
      #184'A"'),
    (Name: 'tests24 3'; Container: '';
      Input: '<!DOCTYPE html>&ThickSpace;';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "'#226#129#159#226 +
      #128#138'"'),
    (Name: 'tests24 4'; Container: '';
      Input: '<!DOCTYPE html>&ThickSpace;A';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "'#226#129#159#226 +
      #128#138'A"'),
    (Name: 'tests24 5'; Container: '';
      Input: '<!DOCTYPE html>&NotSubset;';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "'#226#138#130#226 +
      #131#146'"'),
    (Name: 'tests24 6'; Container: '';
      Input: '<!DOCTYPE html>&NotSubset;A';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "'#226#138#130#226 +
      #131#146'A"'),
    (Name: 'tests24 7'; Container: '';
      Input: '<!DOCTYPE html>&Gopf;';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "'#240#157#148#190 +
      '"'),
    (Name: 'tests24 8'; Container: '';
      Input: '<!DOCTYPE html>&Gopf;A';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "'#240#157#148#190 +
      'A"'),
    (Name: 'tests25 1'; Container: '';
      Input: '<!DOCTYPE html><body><foo>A';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <foo>'#10'|    ' +
      '   "A"'),
    (Name: 'tests25 2'; Container: '';
      Input: '<!DOCTYPE html><body><area>A';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <area>'#10'|   ' +
      '  "A"'),
    (Name: 'tests25 3'; Container: '';
      Input: '<!DOCTYPE html><body><base>A';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <base>'#10'|   ' +
      '  "A"'),
    (Name: 'tests25 4'; Container: '';
      Input: '<!DOCTYPE html><body><basefont>A';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <basefont>'#10'|' +
      '     "A"'),
    (Name: 'tests25 5'; Container: '';
      Input: '<!DOCTYPE html><body><bgsound>A';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <bgsound>'#10'|' +
      '     "A"'),
    (Name: 'tests25 6'; Container: '';
      Input: '<!DOCTYPE html><body><br>A';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <br>'#10'|     ' +
      '"A"'),
    (Name: 'tests25 7'; Container: '';
      Input: '<!DOCTYPE html><body><col>A';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "A"'),
    (Name: 'tests25 8'; Container: '';
      Input: '<!DOCTYPE html><body><command>A';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <command>'#10'|' +
      '       "A"'),
    (Name: 'tests25 9'; Container: '';
      Input: '<!DOCTYPE html><body><embed>A';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <embed>'#10'|  ' +
      '   "A"'),
    (Name: 'tests25 10'; Container: '';
      Input: '<!DOCTYPE html><body><frame>A';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "A"'),
    (Name: 'tests25 11'; Container: '';
      Input: '<!DOCTYPE html><body><hr>A';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <hr>'#10'|     ' +
      '"A"'),
    (Name: 'tests25 12'; Container: '';
      Input: '<!DOCTYPE html><body><img>A';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <img>'#10'|    ' +
      ' "A"'),
    (Name: 'tests25 13'; Container: '';
      Input: '<!DOCTYPE html><body><input>A';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <input>'#10'|  ' +
      '   "A"'),
    (Name: 'tests25 14'; Container: '';
      Input: '<!DOCTYPE html><body><keygen>A';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <keygen>'#10'| ' +
      '    "A"'),
    (Name: 'tests25 15'; Container: '';
      Input: '<!DOCTYPE html><keygen>A</keygen>B';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <keygen>'#10'| ' +
      '    "AB"'),
    (Name: 'tests25 16'; Container: '';
      Input: '</keygen>A';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "A"'),
    (Name: 'tests25 17'; Container: '';
      Input: '<!DOCTYPE html></keygen>A';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "A"'),
    (Name: 'tests25 18'; Container: '';
      Input: '<!DOCTYPE html><head></keygen>A';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "A"'),
    (Name: 'tests25 19'; Container: '';
      Input: '<!DOCTYPE html><head></head></keygen>A';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "A"'),
    (Name: 'tests25 20'; Container: '';
      Input: '<!DOCTYPE html><body></keygen>A';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "A"'),
    (Name: 'tests25 21'; Container: '';
      Input: '<!DOCTYPE html><body><link>A';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <link>'#10'|   ' +
      '  "A"'),
    (Name: 'tests25 22'; Container: '';
      Input: '<!DOCTYPE html><body><meta>A';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <meta>'#10'|   ' +
      '  "A"'),
    (Name: 'tests25 23'; Container: '';
      Input: '<!DOCTYPE html><body><param>A';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <param>'#10'|  ' +
      '   "A"'),
    (Name: 'tests25 24'; Container: '';
      Input: '<!DOCTYPE html><body><source>A';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <source>'#10'| ' +
      '    "A"'),
    (Name: 'tests25 25'; Container: '';
      Input: '<!DOCTYPE html><body><track>A';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <track>'#10'|  ' +
      '   "A"'),
    (Name: 'tests25 26'; Container: '';
      Input: '<!DOCTYPE html><body><wbr>A';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <wbr>'#10'|    ' +
      ' "A"'),
    (Name: 'tests26 1'; Container: '';
      Input: '<!DOCTYPE html><body><a href=''#1''><nobr>1<nobr></a><br><a href=''#2''><nobr>2<nobr></a><br><a href' +
      '=''#3''><nobr>3<nobr></a>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <a>'#10'|      ' +
      ' href="#1"'#10'|       <nobr>'#10'|         "1"'#10'|       <nobr>'#10'|     <nobr>'#10'|       <br>' +
      #10'|       <a>'#10'|         href="#2"'#10'|     <a>'#10'|       href="#2"'#10'|       <nobr>'#10'| ' +
      '        "2"'#10'|       <nobr>'#10'|     <nobr>'#10'|       <br>'#10'|       <a>'#10'|         href=' +
      '"#3"'#10'|     <a>'#10'|       href="#3"'#10'|       <nobr>'#10'|         "3"'#10'|       <nobr>'),
    (Name: 'tests26 2'; Container: '';
      Input: '<!DOCTYPE html><body><b><nobr>1<nobr></b><i><nobr>2<nobr></i>3';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <b>'#10'|      ' +
      ' <nobr>'#10'|         "1"'#10'|       <nobr>'#10'|     <nobr>'#10'|       <i>'#10'|     <i>'#10'|   ' +
      '    <nobr>'#10'|         "2"'#10'|       <nobr>'#10'|     <nobr>'#10'|       "3"'),
    (Name: 'tests26 3'; Container: '';
      Input: '<!DOCTYPE html><body><b><nobr>1<table><nobr></b><i><nobr>2<nobr></i>3';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <b>'#10'|      ' +
      ' <nobr>'#10'|         "1"'#10'|         <nobr>'#10'|           <i>'#10'|         <i>'#10'|          ' +
      ' <nobr>'#10'|             "2"'#10'|           <nobr>'#10'|         <nobr>'#10'|           "3"'#10'| ' +
      '        <table>'),
    (Name: 'tests26 4'; Container: '';
      Input: '<!DOCTYPE html><body><b><nobr>1<table><tr><td><nobr></b><i><nobr>2<nobr></i>3';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <b>'#10'|      ' +
      ' <nobr>'#10'|         "1"'#10'|         <table>'#10'|           <tbody>'#10'|             <tr>'#10'|' +
      '               <td>'#10'|                 <nobr>'#10'|                   <i>'#10'|                 <' +
      'i>'#10'|                   <nobr>'#10'|                     "2"'#10'|                   <nobr>'#10'|' +
      '                 <nobr>'#10'|                   "3"'),
    (Name: 'tests26 5'; Container: '';
      Input: '<!DOCTYPE html><body><b><nobr>1<div><nobr></b><i><nobr>2<nobr></i>3';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <b>'#10'|      ' +
      ' <nobr>'#10'|         "1"'#10'|     <div>'#10'|       <b>'#10'|         <nobr>'#10'|         <nobr>'#10 +
      '|       <nobr>'#10'|         <i>'#10'|       <i>'#10'|         <nobr>'#10'|           "2"'#10'|     ' +
      '    <nobr>'#10'|       <nobr>'#10'|         "3"'),
    (Name: 'tests26 6'; Container: '';
      Input: '<!DOCTYPE html><body><b><nobr>1<nobr></b><div><i><nobr>2<nobr></i>3';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <b>'#10'|      ' +
      ' <nobr>'#10'|         "1"'#10'|       <nobr>'#10'|     <div>'#10'|       <nobr>'#10'|         <i>'#10 +
      '|       <i>'#10'|         <nobr>'#10'|           "2"'#10'|         <nobr>'#10'|       <nobr>'#10'|  ' +
      '       "3"'),
    (Name: 'tests26 7'; Container: '';
      Input: '<!DOCTYPE html><body><b><nobr>1<nobr><ins></b><i><nobr>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <b>'#10'|      ' +
      ' <nobr>'#10'|         "1"'#10'|       <nobr>'#10'|         <ins>'#10'|     <nobr>'#10'|       <i>'#10 +
      '|     <i>'#10'|       <nobr>'),
    (Name: 'tests26 8'; Container: '';
      Input: '<!DOCTYPE html><body><b><nobr>1<ins><nobr></b><i>2';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <b>'#10'|      ' +
      ' <nobr>'#10'|         "1"'#10'|         <ins>'#10'|       <nobr>'#10'|     <nobr>'#10'|       <i>'#10 +
      '|         "2"'),
    (Name: 'tests26 9'; Container: '';
      Input: '<!DOCTYPE html><body><b>1<nobr></b><i><nobr>2</i>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <b>'#10'|      ' +
      ' "1"'#10'|       <nobr>'#10'|     <nobr>'#10'|       <i>'#10'|     <i>'#10'|       <nobr>'#10'|     ' +
      '    "2"'),
    (Name: 'tests26 10'; Container: '';
      Input: '<p><code x</code></p>'#10;
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|       <code>'#10'|         ' +
      'code=""'#10'|         x<=""'#10'|     <code>'#10'|       code=""'#10'|       x<=""'#10'|       "'#10 +
      '"'),
    (Name: 'tests26 11'; Container: '';
      Input: '<!DOCTYPE html><svg><foreignObject><p><i></p>a';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|' +
      '       <svg foreignObject>'#10'|         <p>'#10'|           <i>'#10'|         <i>'#10'|           "' +
      'a"'),
    (Name: 'tests26 12'; Container: '';
      Input: '<!DOCTYPE html><table><tr><td><svg><foreignObject><p><i></p>a';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|  ' +
      '     <tbody>'#10'|         <tr>'#10'|           <td>'#10'|             <svg svg>'#10'|              ' +
      ' <svg foreignObject>'#10'|                 <p>'#10'|                   <i>'#10'|                 <i>' +
      #10'|                   "a"'),
    (Name: 'tests26 13'; Container: '';
      Input: '<!DOCTYPE html><math><mtext><p><i></p>a';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'#10 +
      '|       <math mtext>'#10'|         <p>'#10'|           <i>'#10'|         <i>'#10'|           "a"'),
    (Name: 'tests26 14'; Container: '';
      Input: '<!DOCTYPE html><table><tr><td><math><mtext><p><i></p>a';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|  ' +
      '     <tbody>'#10'|         <tr>'#10'|           <td>'#10'|             <math math>'#10'|            ' +
      '   <math mtext>'#10'|                 <p>'#10'|                   <i>'#10'|                 <i>'#10'|' +
      '                   "a"'),
    (Name: 'tests26 15'; Container: '';
      Input: '<!DOCTYPE html><body><div><!/div>a';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|    ' +
      '   <!-- /div -->'#10'|       "a"'),
    (Name: 'tests26 16'; Container: '';
      Input: '<button><p><button>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <button>'#10'|       <p>'#10'|     <b' +
      'utton>'),
    (Name: 'tests26 17'; Container: '';
      Input: '<svg></p><foo>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|     <p>'#10'|     <fo' +
      'o>'),
    (Name: 'tests26 18'; Container: '';
      Input: '<svg></br><foo>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|     <br>'#10'|     <f' +
      'oo>'),
    (Name: 'tests26 19'; Container: '';
      Input: '<math></p><foo>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'#10'|     <p>'#10'|     <' +
      'foo>'),
    (Name: 'tests26 20'; Container: '';
      Input: '<math></br><foo>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'#10'|     <br>'#10'|     ' +
      '<foo>'),
    (Name: 'tests3 1'; Container: '';
      Input: '<head></head><style></style>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <style>'#10'|   <body>'),
    (Name: 'tests3 2'; Container: '';
      Input: '<head></head><script></script>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|   <body>'),
    (Name: 'tests3 3'; Container: '';
      Input: '<head></head><!-- --><style></style><!-- --><script></script>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <style>'#10'|     <script>'#10'|   <!--   -->'#10'| ' +
      '  <!--   -->'#10'|   <body>'),
    (Name: 'tests3 4'; Container: '';
      Input: '<head></head><!-- -->x<style></style><!-- --><script></script>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <!--   -->'#10'|   <body>'#10'|     "x"'#10'|     <sty' +
      'le>'#10'|     <!--   -->'#10'|     <script>'),
    (Name: 'tests3 5'; Container: '';
      Input: '<!DOCTYPE html><html><head></head><body><pre>'#10'</pre></body></html>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <pre>'),
    (Name: 'tests3 6'; Container: '';
      Input: '<!DOCTYPE html><html><head></head><body><pre>'#10'foo</pre></body></html>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <pre>'#10'|    ' +
      '   "foo"'),
    (Name: 'tests3 7'; Container: '';
      Input: '<!DOCTYPE html><html><head></head><body><pre>'#10#10'foo</pre></body></html>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <pre>'#10'|    ' +
      '   "'#10'foo"'),
    (Name: 'tests3 8'; Container: '';
      Input: '<!DOCTYPE html><html><head></head><body><pre>'#10'foo'#10'</pre></body></html>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <pre>'#10'|    ' +
      '   "foo'#10'"'),
    (Name: 'tests3 9'; Container: '';
      Input: '<!DOCTYPE html><html><head></head><body><pre>x</pre><span>'#10'</span></body></html>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <pre>'#10'|    ' +
      '   "x"'#10'|     <span>'#10'|       "'#10'"'),
    (Name: 'tests3 10'; Container: '';
      Input: '<!DOCTYPE html><html><head></head><body><pre>x'#10'y</pre></body></html>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <pre>'#10'|    ' +
      '   "x'#10'y"'),
    (Name: 'tests3 11'; Container: '';
      Input: '<!DOCTYPE html><html><head></head><body><pre>x<div>'#10'y</pre></body></html>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <pre>'#10'|    ' +
      '   "x"'#10'|       <div>'#10'|         "'#10'y"'),
    (Name: 'tests3 12'; Container: '';
      Input: '<!DOCTYPE html><pre>&#x0a;&#x0a;A</pre>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <pre>'#10'|    ' +
      '   "'#10'A"'),
    (Name: 'tests3 13'; Container: '';
      Input: '<!DOCTYPE html><HTML><META><HEAD></HEAD></HTML>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <meta>'#10'|   <body>'),
    (Name: 'tests3 14'; Container: '';
      Input: '<!DOCTYPE html><HTML><HEAD><head></HEAD></HTML>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'tests3 15'; Container: '';
      Input: '<textarea>foo<span>bar</span><i>baz';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <textarea>'#10'|       "foo<span>bar<' +
      '/span><i>baz"'),
    (Name: 'tests3 16'; Container: '';
      Input: '<title>foo<span>bar</em><i>baz';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <title>'#10'|       "foo<span>bar</em><i>baz"'#10'| ' +
      '  <body>'),
    (Name: 'tests3 17'; Container: '';
      Input: '<!DOCTYPE html><textarea>'#10'</textarea>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <textarea>'),
    (Name: 'tests3 18'; Container: '';
      Input: '<!DOCTYPE html><textarea>'#10'foo</textarea>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <textarea>'#10'|' +
      '       "foo"'),
    (Name: 'tests3 19'; Container: '';
      Input: '<!DOCTYPE html><textarea>'#10#10'foo</textarea>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <textarea>'#10'|' +
      '       "'#10'foo"'),
    (Name: 'tests3 20'; Container: '';
      Input: '<!DOCTYPE html><html><head></head><body><ul><li><div><p><li></ul></body></html>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <ul>'#10'|     ' +
      '  <li>'#10'|         <div>'#10'|           <p>'#10'|       <li>'),
    (Name: 'tests3 21'; Container: '';
      Input: '<!doctype html><nobr><nobr><nobr>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <nobr>'#10'|   ' +
      '  <nobr>'#10'|     <nobr>'),
    (Name: 'tests3 22'; Container: '';
      Input: '<!doctype html><nobr><nobr></nobr><nobr>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <nobr>'#10'|   ' +
      '  <nobr>'#10'|     <nobr>'),
    (Name: 'tests3 23'; Container: '';
      Input: '<!doctype html><html><body><p><table></table></body></html>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|     <' +
      'table>'),
    (Name: 'tests3 24'; Container: '';
      Input: '<p><table></table>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|       <table>'),
    (Name: 'tests5 1'; Container: '';
      Input: '<style> <!-- </style>x';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <style>'#10'|       " <!-- "'#10'|   <body>'#10'|   ' +
      '  "x"'),
    (Name: 'tests5 2'; Container: '';
      Input: '<style> <!-- </style> --> </style>x';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <style>'#10'|       " <!-- "'#10'|     " "'#10'|   <' +
      'body>'#10'|     "--> x"'),
    (Name: 'tests5 3'; Container: '';
      Input: '<style> <!--> </style>x';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <style>'#10'|       " <!--> "'#10'|   <body>'#10'|  ' +
      '   "x"'),
    (Name: 'tests5 4'; Container: '';
      Input: '<style> <!---> </style>x';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <style>'#10'|       " <!---> "'#10'|   <body>'#10'| ' +
      '    "x"'),
    (Name: 'tests5 5'; Container: '';
      Input: '<iframe> <!---> </iframe>x';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <iframe>'#10'|       " <!---> "'#10'|' +
      '     "x"'),
    (Name: 'tests5 6'; Container: '';
      Input: '<iframe> <!--- </iframe>->x</iframe> --> </iframe>x';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <iframe>'#10'|       " <!--- "'#10'| ' +
      '    "->x --> x"'),
    (Name: 'tests5 7'; Container: '';
      Input: '<script> <!-- </script> --> </script>x';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <script>'#10'|       " <!-- "'#10'|     " "'#10'|   ' +
      '<body>'#10'|     "--> x"'),
    (Name: 'tests5 8'; Container: '';
      Input: '<title> <!-- </title> --> </title>x';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <title>'#10'|       " <!-- "'#10'|     " "'#10'|   <' +
      'body>'#10'|     "--> x"'),
    (Name: 'tests5 9'; Container: '';
      Input: '<textarea> <!--- </textarea>->x</textarea> --> </textarea>x';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <textarea>'#10'|       " <!--- "'#10'|' +
      '     "->x --> x"'),
    (Name: 'tests5 10'; Container: '';
      Input: '<style> <!</-- </style>x';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <style>'#10'|       " <!</-- "'#10'|   <body>'#10'| ' +
      '    "x"'),
    (Name: 'tests5 11'; Container: '';
      Input: '<p><xmp></xmp>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|     <xmp>'),
    (Name: 'tests5 12'; Container: '';
      Input: '<xmp> <!-- > --> </xmp>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <xmp>'#10'|       " <!-- > --> "'),
    (Name: 'tests5 13'; Container: '';
      Input: '<title>&amp;</title>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <title>'#10'|       "&"'#10'|   <body>'),
    (Name: 'tests5 14'; Container: '';
      Input: '<title><!--&amp;--></title>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <title>'#10'|       "<!--&-->"'#10'|   <body>'),
    (Name: 'tests5 15'; Container: '';
      Input: '<title><!--</title>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <title>'#10'|       "<!--"'#10'|   <body>'),
    (Name: 'tests5 16'; Container: '';
      Input: '<noscript><!--</noscript>--></noscript>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <noscript>'#10'|       "<!--"'#10'|   <body>'#10'|  ' +
      '   "-->"'),
    (Name: 'tests6 1'; Container: '';
      Input: '<!doctype html></head> <head>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   " "'#10'|   <body>'),
    (Name: 'tests6 2'; Container: '';
      Input: '<!doctype html><form><div></form><div>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <form>'#10'|   ' +
      '    <div>'#10'|         <div>'),
    (Name: 'tests6 3'; Container: '';
      Input: '<!doctype html><title>&amp;</title>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <title>'#10'|       "&"'#10'| ' +
      '  <body>'),
    (Name: 'tests6 4'; Container: '';
      Input: '<!doctype html><title><!--&amp;--></title>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <title>'#10'|       "<!--&-->"' +
      #10'|   <body>'),
    (Name: 'tests6 5'; Container: '';
      Input: '<!doctype>';
      Tree: '#document'#10'| <!DOCTYPE >'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'tests6 6'; Container: '';
      Input: '<!---x';
      Tree: '#document'#10'| <!-- -x -->'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'tests6 7'; Container: '';
      Input: '<frameset></frameset>'#10'foo';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <frameset>'#10'|   "'#10'"'),
    (Name: 'tests6 8'; Container: '';
      Input: '<frameset></frameset>'#10'<noframes>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <frameset>'#10'|   "'#10'"'#10'|   <noframes>'),
    (Name: 'tests6 9'; Container: '';
      Input: '<frameset></frameset>'#10'<div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <frameset>'#10'|   "'#10'"'),
    (Name: 'tests6 10'; Container: '';
      Input: '<frameset></frameset>'#10'</html>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <frameset>'#10'|   "'#10'"'),
    (Name: 'tests6 11'; Container: '';
      Input: '<frameset></frameset>'#10'</div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <frameset>'#10'|   "'#10'"'),
    (Name: 'tests6 12'; Container: '';
      Input: '<form><form>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <form>'),
    (Name: 'tests6 13'; Container: '';
      Input: '<button><button>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <button>'#10'|     <button>'),
    (Name: 'tests6 14'; Container: '';
      Input: '<table><tr><td></th>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <tbody>'#10'|    ' +
      '     <tr>'#10'|           <td>'),
    (Name: 'tests6 15'; Container: '';
      Input: '<table><caption><td>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <caption>'#10'|  ' +
      '     <tbody>'#10'|         <tr>'#10'|           <td>'),
    (Name: 'tests6 16'; Container: '';
      Input: '<table><caption><div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <caption>'#10'|  ' +
      '       <div>'),
    (Name: 'tests6 17'; Container: '';
      Input: '<table><caption><div></caption>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <caption>'#10'|  ' +
      '       <div>'),
    (Name: 'tests6 18'; Container: '';
      Input: '<table><caption></table>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <caption>'),
    (Name: 'tests6 19'; Container: '';
      Input: '<table><caption></body></col></colgroup></html></tbody></td></tfoot></th></thead></tr>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <caption>'),
    (Name: 'tests6 20'; Container: '';
      Input: '<table><caption><div></div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <caption>'#10'|  ' +
      '       <div>'),
    (Name: 'tests6 21'; Container: '';
      Input: '<table><tr><td></body></caption></col></colgroup></html>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <tbody>'#10'|    ' +
      '     <tr>'#10'|           <td>'),
    (Name: 'tests6 22'; Container: '';
      Input: '<table><colgroup>foo';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "foo"'#10'|     <table>'#10'|       <' +
      'colgroup>'),
    (Name: 'tests6 23'; Container: '';
      Input: '<table><colgroup></col>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <colgroup>'),
    (Name: 'tests6 24'; Container: '';
      Input: '<frameset><div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <frameset>'),
    (Name: 'tests6 25'; Container: '';
      Input: '<frameset></div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <frameset>'),
    (Name: 'tests6 26'; Container: '';
      Input: '<table><tr><div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|     <table>'#10'|       <' +
      'tbody>'#10'|         <tr>'),
    (Name: 'tests6 27'; Container: '';
      Input: '<table><tr><div><td>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|     <table>'#10'|       <' +
      'tbody>'#10'|         <tr>'#10'|           <td>'),
    (Name: 'tests6 28'; Container: '';
      Input: '<table><tbody></thead>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <tbody>'),
    (Name: 'tests6 29'; Container: '';
      Input: '<table><tbody></body></caption></col></colgroup></html></td></th></tr>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <tbody>'),
    (Name: 'tests6 30'; Container: '';
      Input: '<table><tbody></div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <tbody>'),
    (Name: 'tests6 31'; Container: '';
      Input: '<table><table>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|     <table>'),
    (Name: 'tests6 32'; Container: '';
      Input: '<table></body></caption></col></colgroup></html></tbody></td></tfoot></th></thead></tr>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'),
    (Name: 'tests6 33'; Container: '';
      Input: '<html><frameset></frameset></html> ';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <frameset>'#10'|   " "'),
    (Name: 'tests6 34'; Container: '';
      Input: '<!DOCTYPE html PUBLIC "-//W3C//DTD HTML 4.01//EN"><html></html>';
      Tree: '#document'#10'| <!DOCTYPE html "-//W3C//DTD HTML 4.01//EN" "">'#10'| <html>'#10'|   <head>'#10'|   <' +
      'body>'),
    (Name: 'tests6 35'; Container: '';
      Input: '<param><frameset></frameset>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <frameset>'),
    (Name: 'tests6 36'; Container: '';
      Input: '<source><frameset></frameset>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <frameset>'),
    (Name: 'tests6 37'; Container: '';
      Input: '<track><frameset></frameset>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <frameset>'),
    (Name: 'tests6 38'; Container: '';
      Input: '</html><frameset></frameset>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <frameset>'),
    (Name: 'tests6 39'; Container: '';
      Input: '</body><frameset></frameset>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <frameset>'),
    (Name: 'tests7 1'; Container: '';
      Input: '<!doctype html><body><title>X</title>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <title>'#10'|  ' +
      '     "X"'),
    (Name: 'tests7 2'; Container: '';
      Input: '<!doctype html><table><title>X</title></table>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <title>'#10'|  ' +
      '     "X"'#10'|     <table>'),
    (Name: 'tests7 3'; Container: '';
      Input: '<!doctype html><head></head><title>X</title>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <title>'#10'|       "X"'#10'| ' +
      '  <body>'),
    (Name: 'tests7 4'; Container: '';
      Input: '<!doctype html></head><title>X</title>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <title>'#10'|       "X"'#10'| ' +
      '  <body>'),
    (Name: 'tests7 5'; Container: '';
      Input: '<!doctype html></head><base>X';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <base>'#10'|   <body>'#10'|   ' +
      '  "X"'),
    (Name: 'tests7 6'; Container: '';
      Input: '<!doctype html></head><basefont>X';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <basefont>'#10'|   <body>'#10'|' +
      '     "X"'),
    (Name: 'tests7 7'; Container: '';
      Input: '<!doctype html></head><bgsound>X';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|     <bgsound>'#10'|   <body>'#10'|' +
      '     "X"'),
    (Name: 'tests7 8'; Container: '';
      Input: '<!doctype html><table><meta></table>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <meta>'#10'|   ' +
      '  <table>'),
    (Name: 'tests7 9'; Container: '';
      Input: '<!doctype html><table>X<tr><td><table> <meta></table></table>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "X"'#10'|     <' +
      'table>'#10'|       <tbody>'#10'|         <tr>'#10'|           <td>'#10'|             <meta>'#10'|   ' +
      '          <table>'#10'|               " "'),
    (Name: 'tests7 10'; Container: '';
      Input: '<!doctype html><html> <head>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'tests7 11'; Container: '';
      Input: '<!doctype html> <head>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'tests7 12'; Container: '';
      Input: '<!doctype html><table><style> <tr>x </style> </table>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|  ' +
      '     <style>'#10'|         " <tr>x "'#10'|       " "'),
    (Name: 'tests7 13'; Container: '';
      Input: '<!doctype html><table><TBODY><script> <tr>x </script> </table>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|  ' +
      '     <tbody>'#10'|         <script>'#10'|           " <tr>x "'#10'|         " "'),
    (Name: 'tests7 14'; Container: '';
      Input: '<!doctype html><p><applet><p>X</p></applet>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' <applet>'#10'|         <p>'#10'|           "X"'),
    (Name: 'tests7 15'; Container: '';
      Input: '<!doctype html><p><object type="application/x-non-existant-plugin"><p>X</p></object>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|      ' +
      ' <object>'#10'|         type="application/x-non-existant-plugin"'#10'|         <p>'#10'|           "' +
      'X"'),
    (Name: 'tests7 16'; Container: '';
      Input: '<!doctype html><listing>'#10'X</listing>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <listing>'#10'|' +
      '       "X"'),
    (Name: 'tests7 17'; Container: '';
      Input: '<!doctype html><select><input>X';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'#10'| ' +
      '    <input>'#10'|     "X"'),
    (Name: 'tests7 18'; Container: '';
      Input: '<!doctype html><select><select>X';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'#10'| ' +
      '    "X"'),
    (Name: 'tests7 19'; Container: '';
      Input: '<!doctype html><table><input type=hidDEN></table>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|  ' +
      '     <input>'#10'|         type="hidDEN"'),
    (Name: 'tests7 20'; Container: '';
      Input: '<!doctype html><table>X<input type=hidDEN></table>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "X"'#10'|     <' +
      'table>'#10'|       <input>'#10'|         type="hidDEN"'),
    (Name: 'tests7 21'; Container: '';
      Input: '<!doctype html><table>  <input type=hidDEN></table>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|  ' +
      '     "  "'#10'|       <input>'#10'|         type="hidDEN"'),
    (Name: 'tests7 22'; Container: '';
      Input: '<!doctype html><table>  <input type=''hidDEN''></table>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|  ' +
      '     "  "'#10'|       <input>'#10'|         type="hidDEN"'),
    (Name: 'tests7 23'; Container: '';
      Input: '<!doctype html><table><input type=" hidden"><input type=hidDEN></table>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <input>'#10'|  ' +
      '     type=" hidden"'#10'|     <table>'#10'|       <input>'#10'|         type="hidDEN"'),
    (Name: 'tests7 24'; Container: '';
      Input: '<!doctype html><table><select>X<tr>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'#10'| ' +
      '      "X"'#10'|     <table>'#10'|       <tbody>'#10'|         <tr>'),
    (Name: 'tests7 25'; Container: '';
      Input: '<!doctype html><select>X</select>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'#10'| ' +
      '      "X"'),
    (Name: 'tests7 26'; Container: '';
      Input: '<!DOCTYPE hTmL><html></html>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'tests7 27'; Container: '';
      Input: '<!DOCTYPE HTML><html></html>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'tests7 28'; Container: '';
      Input: '<div><p>a</x> b';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       <p>'#10'|         "' +
      'a b"'),
    (Name: 'tests7 29'; Container: '';
      Input: '<table><tr><td><code></code> </table>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <tbody>'#10'|    ' +
      '     <tr>'#10'|           <td>'#10'|             <code>'#10'|             " "'),
    (Name: 'tests7 30'; Container: '';
      Input: '<table><b><tr><td>aaa</td></tr>bbb</table>ccc';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <b>'#10'|     <b>'#10'|       "bbb"'#10 +
      '|     <table>'#10'|       <tbody>'#10'|         <tr>'#10'|           <td>'#10'|             "aaa"'#10 +
      '|     <b>'#10'|       "ccc"'),
    (Name: 'tests7 31'; Container: '';
      Input: 'A<table><tr> B</tr> B</table>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "A B B"'#10'|     <table>'#10'|      ' +
      ' <tbody>'#10'|         <tr>'),
    (Name: 'tests7 32'; Container: '';
      Input: 'A<table><tr> B</tr> </em>C</table>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "A BC"'#10'|     <table>'#10'|       ' +
      '<tbody>'#10'|         <tr>'#10'|         " "'),
    (Name: 'tests7 33'; Container: '';
      Input: '<select><keygen>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'#10'|       <keygen>'),
    (Name: 'tests8 1'; Container: '';
      Input: '<div>'#10'<div></div>'#10'</span>x';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       "'#10'"'#10'|      ' +
      ' <div>'#10'|       "'#10'x"'),
    (Name: 'tests8 2'; Container: '';
      Input: '<div>x<div></div>'#10'</span>x';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       "x"'#10'|       <di' +
      'v>'#10'|       "'#10'x"'),
    (Name: 'tests8 3'; Container: '';
      Input: '<div>x<div></div>x</span>x';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       "x"'#10'|       <di' +
      'v>'#10'|       "xx"'),
    (Name: 'tests8 4'; Container: '';
      Input: '<div>x<div></div>y</span>z';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       "x"'#10'|       <di' +
      'v>'#10'|       "yz"'),
    (Name: 'tests8 5'; Container: '';
      Input: '<table><div>x<div></div>x</span>x';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       "x"'#10'|       <di' +
      'v>'#10'|       "xx"'#10'|     <table>'),
    (Name: 'tests8 6'; Container: '';
      Input: '<table><li><li></table>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <li>'#10'|     <li>'#10'|     <table>'),
    (Name: 'tests8 7'; Container: '';
      Input: 'x<table>x';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "xx"'#10'|     <table>'),
    (Name: 'tests8 8'; Container: '';
      Input: 'x<table><table>x';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "x"'#10'|     <table>'#10'|     "x"'#10 +
      '|     <table>'),
    (Name: 'tests8 9'; Container: '';
      Input: '<b>a<div></div><div></b>y';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <b>'#10'|       "a"'#10'|       <div>' +
      #10'|     <div>'#10'|       <b>'#10'|       "y"'),
    (Name: 'tests8 10'; Container: '';
      Input: '<a><div><p></a>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <a>'#10'|     <div>'#10'|       <a>'#10 +
      '|       <p>'#10'|         <a>'),
    (Name: 'tests9 1'; Container: '';
      Input: '<!DOCTYPE html><math></math>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'),
    (Name: 'tests9 2'; Container: '';
      Input: '<!DOCTYPE html><body><math></math>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'),
    (Name: 'tests9 3'; Container: '';
      Input: '<!DOCTYPE html><math><mi>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'#10 +
      '|       <math mi>'),
    (Name: 'tests9 4'; Container: '';
      Input: '<!DOCTYPE html><math><annotation-xml><svg><u>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'#10 +
      '|       <math annotation-xml>'#10'|         <svg svg>'#10'|     <u>'),
    (Name: 'tests9 5'; Container: '';
      Input: '<!DOCTYPE html><body><select><math></math></select>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'#10'| ' +
      '      <math math>'),
    (Name: 'tests9 6'; Container: '';
      Input: '<!DOCTYPE html><body><select><option><math></math></option></select>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'#10'| ' +
      '      <option>'#10'|         <math math>'),
    (Name: 'tests9 7'; Container: '';
      Input: '<!DOCTYPE html><body><table><math></math></table>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'#10 +
      '|     <table>'),
    (Name: 'tests9 8'; Container: '';
      Input: '<!DOCTYPE html><body><table><math><mi>foo</mi></math></table>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'#10 +
      '|       <math mi>'#10'|         "foo"'#10'|     <table>'),
    (Name: 'tests9 9'; Container: '';
      Input: '<!DOCTYPE html><body><table><math><mi>foo</mi><mi>bar</mi></math></table>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'#10 +
      '|       <math mi>'#10'|         "foo"'#10'|       <math mi>'#10'|         "bar"'#10'|     <table>'),
    (Name: 'tests9 10'; Container: '';
      Input: '<!DOCTYPE html><body><table><tbody><math><mi>foo</mi><mi>bar</mi></math></tbody></table>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'#10 +
      '|       <math mi>'#10'|         "foo"'#10'|       <math mi>'#10'|         "bar"'#10'|     <table>'#10 +
      '|       <tbody>'),
    (Name: 'tests9 11'; Container: '';
      Input: '<!DOCTYPE html><body><table><tbody><tr><math><mi>foo</mi><mi>bar</mi></math></tr></tbody></table>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'#10 +
      '|       <math mi>'#10'|         "foo"'#10'|       <math mi>'#10'|         "bar"'#10'|     <table>'#10 +
      '|       <tbody>'#10'|         <tr>'),
    (Name: 'tests9 12'; Container: '';
      Input: '<!DOCTYPE html><body><table><tbody><tr><td><math><mi>foo</mi><mi>bar</mi></math></td></tr></tbody></' +
      'table>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|  ' +
      '     <tbody>'#10'|         <tr>'#10'|           <td>'#10'|             <math math>'#10'|            ' +
      '   <math mi>'#10'|                 "foo"'#10'|               <math mi>'#10'|                 "bar"'),
    (Name: 'tests9 13'; Container: '';
      Input: '<!DOCTYPE html><body><table><tbody><tr><td><math><mi>foo</mi><mi>bar</mi></math><p>baz</td></tr></tb' +
      'ody></table>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|  ' +
      '     <tbody>'#10'|         <tr>'#10'|           <td>'#10'|             <math math>'#10'|            ' +
      '   <math mi>'#10'|                 "foo"'#10'|               <math mi>'#10'|                 "bar"'#10 +
      '|             <p>'#10'|               "baz"'),
    (Name: 'tests9 14'; Container: '';
      Input: '<!DOCTYPE html><body><table><caption><math><mi>foo</mi><mi>bar</mi></math><p>baz</caption></table>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|  ' +
      '     <caption>'#10'|         <math math>'#10'|           <math mi>'#10'|             "foo"'#10'|    ' +
      '       <math mi>'#10'|             "bar"'#10'|         <p>'#10'|           "baz"'),
    (Name: 'tests9 15'; Container: '';
      Input: '<!DOCTYPE html><body><table><caption><math><mi>foo</mi><mi>bar</mi><p>baz</table><p>quux';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|  ' +
      '     <caption>'#10'|         <math math>'#10'|           <math mi>'#10'|             "foo"'#10'|    ' +
      '       <math mi>'#10'|             "bar"'#10'|         <p>'#10'|           "baz"'#10'|     <p>'#10'|' +
      '       "quux"'),
    (Name: 'tests9 16'; Container: '';
      Input: '<!DOCTYPE html><body><table><caption><math><mi>foo</mi><mi>bar</mi>baz</table><p>quux';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|  ' +
      '     <caption>'#10'|         <math math>'#10'|           <math mi>'#10'|             "foo"'#10'|    ' +
      '       <math mi>'#10'|             "bar"'#10'|           "baz"'#10'|     <p>'#10'|       "quux"'),
    (Name: 'tests9 17'; Container: '';
      Input: '<!DOCTYPE html><body><table><colgroup><math><mi>foo</mi><mi>bar</mi><p>baz</table><p>quux';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'#10 +
      '|       <math mi>'#10'|         "foo"'#10'|       <math mi>'#10'|         "bar"'#10'|     <p>'#10'| ' +
      '      "baz"'#10'|     <table>'#10'|       <colgroup>'#10'|     <p>'#10'|       "quux"'),
    (Name: 'tests9 18'; Container: '';
      Input: '<!DOCTYPE html><body><table><tr><td><select><math><mi>foo</mi><mi>bar</mi><p>baz</table><p>quux';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|  ' +
      '     <tbody>'#10'|         <tr>'#10'|           <td>'#10'|             <select>'#10'|               ' +
      '<math math>'#10'|                 <math mi>'#10'|                   "foo"'#10'|                 <mat' +
      'h mi>'#10'|                   "bar"'#10'|               <p>'#10'|                 "baz"'#10'|     <p' +
      '>'#10'|       "quux"'),
    (Name: 'tests9 19'; Container: '';
      Input: '<!DOCTYPE html><body><table><select><math><mi>foo</mi><mi>bar</mi><p>baz</table><p>quux';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'#10'| ' +
      '      <math math>'#10'|         <math mi>'#10'|           "foo"'#10'|         <math mi>'#10'|       ' +
      '    "bar"'#10'|       <p>'#10'|         "baz"'#10'|     <table>'#10'|     <p>'#10'|       "quux"'),
    (Name: 'tests9 20'; Container: '';
      Input: '<!DOCTYPE html><body></body></html><math><mi>foo</mi><mi>bar</mi><p>baz';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'#10 +
      '|       <math mi>'#10'|         "foo"'#10'|       <math mi>'#10'|         "bar"'#10'|     <p>'#10'| ' +
      '      "baz"'),
    (Name: 'tests9 21'; Container: '';
      Input: '<!DOCTYPE html><body></body><math><mi>foo</mi><mi>bar</mi><p>baz';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'#10 +
      '|       <math mi>'#10'|         "foo"'#10'|       <math mi>'#10'|         "bar"'#10'|     <p>'#10'| ' +
      '      "baz"'),
    (Name: 'tests9 22'; Container: '';
      Input: '<!DOCTYPE html><frameset><math><mi></mi><mi></mi><p><span>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <frameset>'),
    (Name: 'tests9 23'; Container: '';
      Input: '<!DOCTYPE html><frameset></frameset><math><mi></mi><mi></mi><p><span>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <frameset>'),
    (Name: 'tests9 24'; Container: '';
      Input: '<!DOCTYPE html><body xlink:href=foo><math xlink:href=foo></math>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     xlink:href="foo' +
      '"'#10'|     <math math>'#10'|       xlink href="foo"'),
    (Name: 'tests9 25'; Container: '';
      Input: '<!DOCTYPE html><body xlink:href=foo xml:lang=en><math><mi xml:lang=en xlink:href=foo></mi></math>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     xlink:href="foo' +
      '"'#10'|     xml:lang="en"'#10'|     <math math>'#10'|       <math mi>'#10'|         xlink href="foo"' +
      #10'|         xml lang="en"'),
    (Name: 'tests9 26'; Container: '';
      Input: '<!DOCTYPE html><body xlink:href=foo xml:lang=en><math><mi xml:lang=en xlink:href=foo /></math>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     xlink:href="foo' +
      '"'#10'|     xml:lang="en"'#10'|     <math math>'#10'|       <math mi>'#10'|         xlink href="foo"' +
      #10'|         xml lang="en"'),
    (Name: 'tests9 27'; Container: '';
      Input: '<!DOCTYPE html><body xlink:href=foo xml:lang=en><math><mi xml:lang=en xlink:href=foo />bar</math>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     xlink:href="foo' +
      '"'#10'|     xml:lang="en"'#10'|     <math math>'#10'|       <math mi>'#10'|         xlink href="foo"' +
      #10'|         xml lang="en"'#10'|       "bar"'),
    (Name: 'tricky01 1'; Container: '';
      Input: '<b><p>Bold </b> Not bold</p>'#10'Also not bold.';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <b>'#10'|     <p>'#10'|       <b>'#10 +
      '|         "Bold "'#10'|       " Not bold"'#10'|     "'#10'Also not bold."'),
    (Name: 'tricky01 2'; Container: '';
      Input: '<html>'#10'<font color=red><i>Italic and Red<p>Italic and Red </font> Just italic.</p> Italic only.<' +
      '/i> Plain'#10'<p>I should not be red. <font color=red>Red. <i>Italic and red.</p>'#10'<p>Italic and ' +
      'red. </i> Red.</font> I should not be red.</p>'#10'<b>Bold <i>Bold and italic</b> Only Italic </i> P' +
      'lain';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <font>'#10'|       color="red"'#10'| ' +
      '      <i>'#10'|         "Italic and Red"'#10'|     <i>'#10'|       <p>'#10'|         <font>'#10'|   ' +
      '        color="red"'#10'|           "Italic and Red "'#10'|         " Just italic."'#10'|       " It' +
      'alic only."'#10'|     " Plain'#10'"'#10'|     <p>'#10'|       "I should not be red. "'#10'|       <f' +
      'ont>'#10'|         color="red"'#10'|         "Red. "'#10'|         <i>'#10'|           "Italic and r' +
      'ed."'#10'|     <font>'#10'|       color="red"'#10'|       <i>'#10'|         "'#10'"'#10'|     <p>'#10 +
      '|       <font>'#10'|         color="red"'#10'|         <i>'#10'|           "Italic and red. "'#10'| ' +
      '        " Red."'#10'|       " I should not be red."'#10'|     "'#10'"'#10'|     <b>'#10'|       "Bol' +
      'd "'#10'|       <i>'#10'|         "Bold and italic"'#10'|     <i>'#10'|       " Only Italic "'#10'| ' +
      '    " Plain"'),
    (Name: 'tricky01 3'; Container: '';
      Input: '<html><body>'#10'<p><font size="7">First paragraph.</p>'#10'<p>Second paragraph.</p></font>'#10'<b><' +
      'p><i>Bold and Italic</b> Italic</p>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "'#10'"'#10'|     <p>'#10'|       <fo' +
      'nt>'#10'|         size="7"'#10'|         "First paragraph."'#10'|     <font>'#10'|       size="7"'#10 +
      '|       "'#10'"'#10'|       <p>'#10'|         "Second paragraph."'#10'|     "'#10'"'#10'|     <b>'#10 +
      '|     <p>'#10'|       <b>'#10'|         <i>'#10'|           "Bold and Italic"'#10'|       <i>'#10'| ' +
      '        " Italic"'),
    (Name: 'tricky01 4'; Container: '';
      Input: '<html>'#10'<dl>'#10'<dt><b>Boo'#10'<dd>Goo?'#10'</dl>'#10'</html>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <dl>'#10'|       "'#10'"'#10'|       ' +
      '<dt>'#10'|         <b>'#10'|           "Boo'#10'"'#10'|       <dd>'#10'|         <b>'#10'|          ' +
      ' "Goo?'#10'"'#10'|     <b>'#10'|       "'#10'"'),
    (Name: 'tricky01 5'; Container: '';
      Input: '<html><body>'#10'<label><a><div>Hello<div>World</div></a></label>  '#10'</body></html>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "'#10'"'#10'|     <label>'#10'|      ' +
      ' <a>'#10'|       <div>'#10'|         <a>'#10'|           "Hello"'#10'|           <div>'#10'|        ' +
      '     "World"'#10'|         "  '#10'"'),
    (Name: 'tricky01 6'; Container: '';
      Input: '<table><center> <font>a</center> <img> <tr><td> </td> </tr> </table>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <center>'#10'|       " "'#10'|       ' +
      '<font>'#10'|         "a"'#10'|     <font>'#10'|       <img>'#10'|       " "'#10'|     <table>'#10'| ' +
      '      " "'#10'|       <tbody>'#10'|         <tr>'#10'|           <td>'#10'|             " "'#10'|   ' +
      '        " "'#10'|         " "'),
    (Name: 'tricky01 7'; Container: '';
      Input: '<table><tr><p><a><p>You should see this text.';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|       <a>'#10'|     <p>'#10 +
      '|       <a>'#10'|         "You should see this text."'#10'|     <table>'#10'|       <tbody>'#10'|   ' +
      '      <tr>'),
    (Name: 'tricky01 8'; Container: '';
      Input: '<TABLE>'#10'<TR>'#10'<CENTER><CENTER><TD></TD></TR><TR>'#10'<FONT>'#10'<TABLE><tr></tr></TABLE>'#10'<' +
      '/P>'#10'<a></font><font></a>'#10'This page contains an insanely badly-nested tag sequence.';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <center>'#10'|       <center>'#10'|  ' +
      '   <font>'#10'|       "'#10'"'#10'|     <table>'#10'|       "'#10'"'#10'|       <tbody>'#10'|       ' +
      '  <tr>'#10'|           "'#10'"'#10'|           <td>'#10'|         <tr>'#10'|           "'#10'"'#10'|' +
      '     <table>'#10'|       <tbody>'#10'|         <tr>'#10'|     <font>'#10'|       "'#10'"'#10'|      ' +
      ' <p>'#10'|       "'#10'"'#10'|       <a>'#10'|     <a>'#10'|       <font>'#10'|     <font>'#10'|    ' +
      '   "'#10'This page contains an insanely badly-nested tag sequence."'),
    (Name: 'tricky01 9'; Container: '';
      Input: '<html>'#10'<body>'#10'<b><nobr><div>This text is in a div inside a nobr</nobr>More text that should ' +
      'not be in the nobr, i.e., the'#10'nobr should have closed the div inside it implicitly. </b><pre>A p' +
      're tag outside everything else.</pre>'#10'</body>'#10'</html>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "'#10'"'#10'|     <b>'#10'|       <no' +
      'br>'#10'|     <div>'#10'|       <b>'#10'|         <nobr>'#10'|           "This text is in a div insi' +
      'de a nobr"'#10'|         "More text that should not be in the nobr, i.e., the'#10'nobr should have c' +
      'losed the div inside it implicitly. "'#10'|       <pre>'#10'|         "A pre tag outside everything ' +
      'else."'#10'|       "'#10#10'"'),
    (Name: 'webkit01 1'; Container: '';
      Input: 'Test';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "Test"'),
    (Name: 'webkit01 2'; Container: '';
      Input: '<div></div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'),
    (Name: 'webkit01 3'; Container: '';
      Input: '<div>Test</div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       "Test"'),
    (Name: 'webkit01 4'; Container: '';
      Input: '<di';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'webkit01 5'; Container: '';
      Input: '<div>Hello</div>'#10'<script>'#10'console.log("PASS");'#10'</script>'#10'<div>Bye</div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       "Hello"'#10'|     "' +
      #10'"'#10'|     <script>'#10'|       "'#10'console.log("PASS");'#10'"'#10'|     "'#10'"'#10'|     <di' +
      'v>'#10'|       "Bye"'),
    (Name: 'webkit01 6'; Container: '';
      Input: '<div foo="bar">Hello</div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       foo="bar"'#10'|    ' +
      '   "Hello"'),
    (Name: 'webkit01 7'; Container: '';
      Input: '<div>Hello</div>'#10'<script>'#10'console.log("FOO<span>BAR</span>BAZ");'#10'</script>'#10'<div>Bye<' +
      '/div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       "Hello"'#10'|     "' +
      #10'"'#10'|     <script>'#10'|       "'#10'console.log("FOO<span>BAR</span>BAZ");'#10'"'#10'|     "'#10 +
      '"'#10'|     <div>'#10'|       "Bye"'),
    (Name: 'webkit01 8'; Container: '';
      Input: '<foo bar="baz"></foo><potato quack="duck"></potato>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <foo>'#10'|       bar="baz"'#10'|    ' +
      ' <potato>'#10'|       quack="duck"'),
    (Name: 'webkit01 9'; Container: '';
      Input: '<foo bar="baz"><potato quack="duck"></potato></foo>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <foo>'#10'|       bar="baz"'#10'|    ' +
      '   <potato>'#10'|         quack="duck"'),
    (Name: 'webkit01 10'; Container: '';
      Input: '<foo></foo bar="baz"><potato></potato quack="duck">';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <foo>'#10'|     <potato>'),
    (Name: 'webkit01 11'; Container: '';
      Input: '</ tttt>';
      Tree: '#document'#10'| <!--  tttt -->'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'webkit01 12'; Container: '';
      Input: '<div FOO ><img><img></div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       foo=""'#10'|       ' +
      '<img>'#10'|       <img>'),
    (Name: 'webkit01 13'; Container: '';
      Input: '<p>Test</p<p>Test2</p>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|       "TestTest2"'),
    (Name: 'webkit01 14'; Container: '';
      Input: '<rdar://problem/6869687>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <rdar:>'#10'|       6869687=""'#10'| ' +
      '      problem=""'),
    (Name: 'webkit01 15'; Container: '';
      Input: '<A>test< /A>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <a>'#10'|       "test< /A>"'),
    (Name: 'webkit01 16'; Container: '';
      Input: '&lt;';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "<"'),
    (Name: 'webkit01 17'; Container: '';
      Input: '<body foo=''bar''><body foo=''baz'' yo=''mama''>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     foo="bar"'#10'|     yo="mama"'),
    (Name: 'webkit01 18'; Container: '';
      Input: '<body></br foo="bar"></body>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <br>'),
    (Name: 'webkit01 19'; Container: '';
      Input: '<bdy><br foo="bar"></body>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <bdy>'#10'|       <br>'#10'|         ' +
      'foo="bar"'),
    (Name: 'webkit01 20'; Container: '';
      Input: '<body></body></br foo="bar">';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <br>'),
    (Name: 'webkit01 21'; Container: '';
      Input: '<bdy></body><br foo="bar">';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <bdy>'#10'|       <br>'#10'|         ' +
      'foo="bar"'),
    (Name: 'webkit01 22'; Container: '';
      Input: '<html><body></body></html><!-- Hi there -->';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'| <!--  Hi there  -->'),
    (Name: 'webkit01 23'; Container: '';
      Input: '<html><body></body></html><!-- Comment A --><!-- Comment B --><!-- Comment C --><!-- Comment D --><!' +
      '-- Comment E -->';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'| <!--  Comment A  -->'#10'| <!--  Comment ' +
      'B  -->'#10'| <!--  Comment C  -->'#10'| <!--  Comment D  -->'#10'| <!--  Comment E  -->'),
    (Name: 'webkit01 24'; Container: '';
      Input: '<html><body></body></html>x<!-- Hi there -->';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "x"'#10'|     <!--  Hi there  -->'),
    (Name: 'webkit01 25'; Container: '';
      Input: '<html><body></body></html>x<!-- Hi there --></html><!-- Again -->';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "x"'#10'|     <!--  Hi there  -->'#10 +
      '| <!--  Again  -->'),
    (Name: 'webkit01 26'; Container: '';
      Input: '<html><body></body></html>x<!-- Hi there --></body></html><!-- Again -->';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "x"'#10'|     <!--  Hi there  -->'#10 +
      '| <!--  Again  -->'),
    (Name: 'webkit01 27'; Container: '';
      Input: '<html><body></body>'#10'   <!-- Hi there --></html>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "'#10'   "'#10'|   <!--  Hi there  --' +
      '>'),
    (Name: 'webkit01 28'; Container: '';
      Input: '<html><body></body></html>'#10'   <!-- Hi there -->';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "'#10'   "'#10'| <!--  Hi there  -->'),
    (Name: 'webkit01 29'; Container: '';
      Input: '<html><body><ruby><div><rp>xx</rp></div></ruby></body></html>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <ruby>'#10'|       <div>'#10'|       ' +
      '  <rp>'#10'|           "xx"'),
    (Name: 'webkit01 30'; Container: '';
      Input: '<html><body><ruby><div><rt>xx</rt></div></ruby></body></html>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <ruby>'#10'|       <div>'#10'|       ' +
      '  <rt>'#10'|           "xx"'),
    (Name: 'webkit01 31'; Container: '';
      Input: '<html><frameset><!--1--><noframes>A</noframes><!--2--></frameset><!--3--><noframes>B</noframes><!--4' +
      '--></html><!--5--><noframes>C</noframes><!--6-->';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <frameset>'#10'|     <!-- 1 -->'#10'|     <noframes>'#10 +
      '|       "A"'#10'|     <!-- 2 -->'#10'|   <!-- 3 -->'#10'|   <noframes>'#10'|     "B"'#10'|   <!-- 4 ' +
      '-->'#10'|   <noframes>'#10'|     "C"'#10'| <!-- 5 -->'#10'| <!-- 6 -->'),
    (Name: 'webkit01 32'; Container: '';
      Input: '<select><option>A<select><option>B<select><option>C<select><option>D<select><option>E<select><option' +
      '>F<select><option>G<select>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'#10'|       <option>'#10'|  ' +
      '       "A"'#10'|     <option>'#10'|       "B"'#10'|       <select>'#10'|         <option>'#10'|     ' +
      '      "C"'#10'|     <option>'#10'|       "D"'#10'|       <select>'#10'|         <option>'#10'|      ' +
      '     "E"'#10'|     <option>'#10'|       "F"'#10'|       <select>'#10'|         <option>'#10'|       ' +
      '    "G"'),
    (Name: 'webkit01 33'; Container: '';
      Input: '<dd><dd><dt><dt><dd><li><li>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <dd>'#10'|     <dd>'#10'|     <dt>'#10 +
      '|     <dt>'#10'|     <dd>'#10'|       <li>'#10'|       <li>'),
    (Name: 'webkit01 34'; Container: '';
      Input: '<div><b></div><div><nobr>a<nobr>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       <b>'#10'|     <div>' +
      #10'|       <b>'#10'|         <nobr>'#10'|           "a"'#10'|         <nobr>'),
    (Name: 'webkit01 35'; Container: '';
      Input: '<head></head>'#10'<body></body>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   "'#10'"'#10'|   <body>'),
    (Name: 'webkit01 36'; Container: '';
      Input: '<head></head> <style></style>ddd';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|     <style>'#10'|   " "'#10'|   <body>'#10'|     "ddd"'),
    (Name: 'webkit01 37'; Container: '';
      Input: '<kbd><table></kbd><col><select><tr>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <kbd>'#10'|       <select>'#10'|     ' +
      '  <table>'#10'|         <colgroup>'#10'|           <col>'#10'|         <tbody>'#10'|           <tr>'),
    (Name: 'webkit01 38'; Container: '';
      Input: '<kbd><table></kbd><col><select><tr></table><div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <kbd>'#10'|       <select>'#10'|     ' +
      '  <table>'#10'|         <colgroup>'#10'|           <col>'#10'|         <tbody>'#10'|           <tr>'#10 +
      '|       <div>'),
    (Name: 'webkit01 39'; Container: '';
      Input: '<a><li><style></style><title></title></a>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <a>'#10'|     <li>'#10'|       <a>'#10 +
      '|         <style>'#10'|         <title>'),
    (Name: 'webkit01 40'; Container: '';
      Input: '<font></p><p><meta><title></title></font>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <font>'#10'|       <p>'#10'|     <p>'#10 +
      '|       <font>'#10'|         <meta>'#10'|         <title>'),
    (Name: 'webkit01 41'; Container: '';
      Input: '<a><center><title></title><a>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <a>'#10'|     <center>'#10'|       <a' +
      '>'#10'|         <title>'#10'|       <a>'),
    (Name: 'webkit01 42'; Container: '';
      Input: '<svg><title><div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|       <svg title>'#10 +
      '|         <div>'),
    (Name: 'webkit01 43'; Container: '';
      Input: '<svg><title><rect><div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|       <svg title>'#10 +
      '|         <rect>'#10'|           <div>'),
    (Name: 'webkit01 44'; Container: '';
      Input: '<svg><title><svg><div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|       <svg title>'#10 +
      '|         <svg svg>'#10'|         <div>'),
    (Name: 'webkit01 45'; Container: '';
      Input: '<img <="" FAIL>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <img>'#10'|       <=""'#10'|       fa' +
      'il=""'),
    (Name: 'webkit01 46'; Container: '';
      Input: '<ul><li><div id=''foo''/>A</li><li>B<div>C</div></li></ul>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <ul>'#10'|       <li>'#10'|         <' +
      'div>'#10'|           id="foo"'#10'|           "A"'#10'|       <li>'#10'|         "B"'#10'|         <' +
      'div>'#10'|           "C"'),
    (Name: 'webkit01 47'; Container: '';
      Input: '<svg><em><desc></em>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|     <em>'#10'|       ' +
      '<desc>'),
    (Name: 'webkit01 48'; Container: '';
      Input: '<table><tr><td><svg><desc><td></desc><circle>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <tbody>'#10'|    ' +
      '     <tr>'#10'|           <td>'#10'|             <svg svg>'#10'|               <svg desc>'#10'|     ' +
      '      <td>'#10'|             <circle>'),
    (Name: 'webkit01 49'; Container: '';
      Input: '<svg><tfoot></mi><td>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|       <svg tfoot>'#10 +
      '|         <svg td>'),
    (Name: 'webkit01 50'; Container: '';
      Input: '<math><mrow><mrow><mn>1</mn></mrow><mi>a</mi></mrow></math>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'#10'|       <math mrow>'#10 +
      '|         <math mrow>'#10'|           <math mn>'#10'|             "1"'#10'|         <math mi>'#10'| ' +
      '          "a"'),
    (Name: 'webkit01 51'; Container: '';
      Input: '<!doctype html><input type="hidden"><frameset>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <frameset>'),
    (Name: 'webkit01 52'; Container: '';
      Input: '<!doctype html><input type="button"><frameset>';
      Tree: '#document'#10'| <!DOCTYPE html>'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <input>'#10'|  ' +
      '     type="button"'),
    (Name: 'webkit02 1'; Container: '';
      Input: '<foo bar=qux/>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <foo>'#10'|       bar="qux/"'),
    (Name: 'webkit02 2'; Container: '';
      Input: '<p id="status"><noscript><strong>A</strong></noscript><span>B</span></p>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <p>'#10'|       id="status"'#10'|    ' +
      '   <noscript>'#10'|         "<strong>A</strong>"'#10'|       <span>'#10'|         "B"'),
    (Name: 'webkit02 3'; Container: '';
      Input: '<div><sarcasm><div></div></sarcasm></div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       <sarcasm>'#10'|    ' +
      '     <div>'),
    (Name: 'webkit02 4'; Container: '';
      Input: '<html><body><img src="" border="0" alt="><div>A</div></body></html>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'),
    (Name: 'webkit02 5'; Container: '';
      Input: '<table><td></tbody>A';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     "A"'#10'|     <table>'#10'|       <tb' +
      'ody>'#10'|         <tr>'#10'|           <td>'),
    (Name: 'webkit02 6'; Container: '';
      Input: '<table><td></thead>A';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <tbody>'#10'|    ' +
      '     <tr>'#10'|           <td>'#10'|             "A"'),
    (Name: 'webkit02 7'; Container: '';
      Input: '<table><td></tfoot>A';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <tbody>'#10'|    ' +
      '     <tr>'#10'|           <td>'#10'|             "A"'),
    (Name: 'webkit02 8'; Container: '';
      Input: '<table><thead><td></tbody>A';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <thead>'#10'|    ' +
      '     <tr>'#10'|           <td>'#10'|             "A"'),
    (Name: 'webkit02 9'; Container: '';
      Input: '<legend>test</legend>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <legend>'#10'|       "test"'),
    (Name: 'webkit02 10'; Container: '';
      Input: '<table><input>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <input>'#10'|     <table>'),
    (Name: 'webkit02 11'; Container: '';
      Input: '<b><em><foo><foo><aside></b>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <b>'#10'|       <em>'#10'|         <f' +
      'oo>'#10'|           <foo>'#10'|     <em>'#10'|       <aside>'#10'|         <b>'),
    (Name: 'webkit02 12'; Container: '';
      Input: '<b><em><foo><foo><aside></b></em>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <b>'#10'|       <em>'#10'|         <f' +
      'oo>'#10'|           <foo>'#10'|     <em>'#10'|     <aside>'#10'|       <em>'#10'|         <b>'),
    (Name: 'webkit02 13'; Container: '';
      Input: '<b><em><foo><foo><foo><aside></b>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <b>'#10'|       <em>'#10'|         <f' +
      'oo>'#10'|           <foo>'#10'|             <foo>'#10'|     <aside>'#10'|       <b>'),
    (Name: 'webkit02 14'; Container: '';
      Input: '<b><em><foo><foo><foo><aside></b></em>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <b>'#10'|       <em>'#10'|         <f' +
      'oo>'#10'|           <foo>'#10'|             <foo>'#10'|     <aside>'#10'|       <b>'),
    (Name: 'webkit02 15'; Container: '';
      Input: '<svg><foreignObject><div>foo</div><plaintext></foreignObject></svg><div>bar</div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|       <svg foreignObj' +
      'ect>'#10'|         <div>'#10'|           "foo"'#10'|         <plaintext>'#10'|           "</foreignO' +
      'bject></svg><div>bar</div>"'),
    (Name: 'webkit02 16'; Container: '';
      Input: '<svg><foreignObject></foreignObject><title></svg>foo';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|       <svg foreignObj' +
      'ect>'#10'|       <svg title>'#10'|     "foo"'),
    (Name: 'webkit02 17'; Container: '';
      Input: '</foreignObject><plaintext><div>foo</div>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <plaintext>'#10'|       "<div>foo</di' +
      'v>"'),
    (Name: 'webkit02 18'; Container: '';
      Input: '<svg xml:base xml:lang xml:space xml:baaah definitionurl>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <svg svg>'#10'|       definitionurl="' +
      '"'#10'|       xml lang=""'#10'|       xml space=""'#10'|       xml:baaah=""'#10'|       xml:base=""'),
    (Name: 'webkit02 19'; Container: '';
      Input: '<math definitionurl xlink:title xlink:show>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'#10'|       definitionURL' +
      '=""'#10'|       xlink show=""'#10'|       xlink title=""'),
    (Name: 'webkit02 20'; Container: '';
      Input: '<math DEFINITIONURL>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <math math>'#10'|       definitionURL' +
      '=""'),
    (Name: 'webkit02 21'; Container: '';
      Input: '<select><hr>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'#10'|       <hr>'),
    (Name: 'webkit02 22'; Container: '';
      Input: '<select><option><hr>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'#10'|       <option>'#10'|  ' +
      '     <hr>'),
    (Name: 'webkit02 23'; Container: '';
      Input: '<select><optgroup><option><hr>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'#10'|       <optgroup>'#10'|' +
      '         <option>'#10'|       <hr>'),
    (Name: 'webkit02 24'; Container: '';
      Input: '<select><optgroup><hr>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'#10'|       <optgroup>'#10'|' +
      '       <hr>'),
    (Name: 'webkit02 25'; Container: '';
      Input: '<select><option><optgroup><hr>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'#10'|       <option>'#10'|  ' +
      '     <optgroup>'#10'|       <hr>'),
    (Name: 'webkit02 26'; Container: '';
      Input: '<table><tr><td><select><hr>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <tbody>'#10'|    ' +
      '     <tr>'#10'|           <td>'#10'|             <select>'#10'|               <hr>'),
    (Name: 'webkit02 27'; Container: '';
      Input: '<table><tr><td><select><option><hr>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <tbody>'#10'|    ' +
      '     <tr>'#10'|           <td>'#10'|             <select>'#10'|               <option>'#10'|        ' +
      '       <hr>'),
    (Name: 'webkit02 28'; Container: '';
      Input: '<table><tr><td><select><optgroup><option><hr>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <tbody>'#10'|    ' +
      '     <tr>'#10'|           <td>'#10'|             <select>'#10'|               <optgroup>'#10'|      ' +
      '           <option>'#10'|               <hr>'),
    (Name: 'webkit02 29'; Container: '';
      Input: '<table><tr><td><select><optgroup><hr>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <tbody>'#10'|    ' +
      '     <tr>'#10'|           <td>'#10'|             <select>'#10'|               <optgroup>'#10'|      ' +
      '         <hr>'),
    (Name: 'webkit02 30'; Container: '';
      Input: '<table><tr><td><select><option><optgroup><hr>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <table>'#10'|       <tbody>'#10'|    ' +
      '     <tr>'#10'|           <td>'#10'|             <select>'#10'|               <option>'#10'|        ' +
      '       <optgroup>'#10'|               <hr>'),
    (Name: 'webkit02 31'; Container: '';
      Input: '<select><div><i></div><option>option';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'#10'|       <div>'#10'|     ' +
      '    <i>'#10'|       <i>'#10'|         <option>'#10'|           "option"'),
    (Name: 'webkit02 32'; Container: '';
      Input: '<div><i></div><option>option';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <div>'#10'|       <i>'#10'|     <i>'#10 +
      '|       <option>'#10'|         "option"'),
    (Name: 'webkit02 33'; Container: '';
      Input: '<select><div>div 1</div><button>button</button><div>div 2</div><datalist><option>option</option></da' +
      'talist><div>div 3</div></select>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'#10'|       <div>'#10'|     ' +
      '    "div 1"'#10'|       <button>'#10'|         "button"'#10'|       <div>'#10'|         "div 2"'#10'|' +
      '       <datalist>'#10'|         <option>'#10'|           "option"'#10'|       <div>'#10'|         "d' +
      'iv 3"'),
    (Name: 'webkit02 34'; Container: '';
      Input: '<select><button>button</select>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'#10'|       <button>'#10'|  ' +
      '       "button"'),
    (Name: 'webkit02 35'; Container: '';
      Input: '<select><datalist>datalist</select>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'#10'|       <datalist>'#10'|' +
      '         "datalist"'),
    (Name: 'webkit02 36'; Container: '';
      Input: '<select><button><select></select></button></select>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'#10'|       <button>'),
    (Name: 'webkit02 37'; Container: '';
      Input: '<select><button><div><select></select>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'#10'|       <button>'#10'|  ' +
      '       <div>'),
    (Name: 'webkit02 38'; Container: '';
      Input: '<select><div><option><img>option</option></div></select>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'#10'|       <div>'#10'|     ' +
      '    <option>'#10'|           <img>'#10'|           "option"'),
    (Name: 'webkit02 39'; Container: '';
      Input: '<select><input>';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'#10'|     <input>'),
    (Name: 'webkit02 40'; Container: '';
      Input: '<select><button><selectedcontent></button><option>X';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'#10'|       <button>'#10'|  ' +
      '       <selectedcontent>'#10'|           "X"'#10'|       <option>'#10'|         "X"'),
    (Name: 'webkit02 41'; Container: '';
      Input: '<select><button><selectedcontent></button><option>x<i>i<b>ib</i>b';
      Tree: '#document'#10'| <html>'#10'|   <head>'#10'|   <body>'#10'|     <select>'#10'|       <button>'#10'|  ' +
      '       <selectedcontent>'#10'|           "x"'#10'|           <i>'#10'|             "i"'#10'|        ' +
      '     <b>'#10'|               "ib"'#10'|           <b>'#10'|             "b"'#10'|       <option>'#10 +
      '|         "x"'#10'|         <i>'#10'|           "i"'#10'|           <b>'#10'|             "ib"'#10'|' +
      '         <b>'#10'|           "b"'));
