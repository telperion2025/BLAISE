{ Made by tools/net_tests.py from the tests of QUICHE in Chromium 150.0.7871.323; do not edit.
  Copyright 2014 The Chromium Authors. BSD licence, see LICENSE. }
const
  C3_RequestExamples: array[0..2, 0..2] of RawByteString = (
    ('828684410f7777772e6578616d706c652e636f6d',
     ':method: GET'#10':scheme: http'#10':path: /'#10':authority: www.example.com'#10,
     '57'),
    ('828684be58086e6f2d6361636865',
     ':method: GET'#10':scheme: http'#10':path: /'#10':authority: www.example.com'#10 +
      'cache-control: no-cache'#10,
     '110'),
    ('828785bf400a637573746f6d2d6b65790c637573746f6d2d76616c7565',
     ':method: GET'#10':scheme: https'#10':path: /index.html'#10 +
      ':authority: www.example.com'#10'custom-key: custom-value'#10,
     '164'));
  C4_RequestExamplesWithHuffmanEncoding: array[0..2, 0..2] of RawByteString = (
    ('828684418cf1e3c2e5f23a6ba0ab90f4ff',
     ':method: GET'#10':scheme: http'#10':path: /'#10':authority: www.example.com'#10,
     '57'),
    ('828684be5886a8eb10649cbf',
     ':method: GET'#10':scheme: http'#10':path: /'#10':authority: www.example.com'#10 +
      'cache-control: no-cache'#10,
     '110'),
    ('828785bf408825a849e95ba97d7f8925a849e95bb8e8b4bf',
     ':method: GET'#10':scheme: https'#10':path: /index.html'#10 +
      ':authority: www.example.com'#10'custom-key: custom-value'#10,
     '164'));
  C5_ResponseExamples: array[0..2, 0..2] of RawByteString = (
    ('4803333032580770726976617465611d4d6f6e2c203231204f6374203230' +
      '31332032303a31333a323120474d546e1768747470733a2f2f7777772e65' +
      '78616d706c652e636f6d',
     ':status: 302'#10'cache-control: private'#10'date: Mon, 21 Oct 2013 20:13:21 GMT'#10 +
      'location: https://www.example.com'#10,
     '222'),
    ('4803333037c1c0bf',
     ':status: 307'#10'cache-control: private'#10'date: Mon, 21 Oct 2013 20:13:21 GMT'#10 +
      'location: https://www.example.com'#10,
     '222'),
    ('88c1611d4d6f6e2c203231204f637420323031332032303a31333a323220' +
      '474d54c05a04677a69707738666f6f3d4153444a4b48514b425a584f5157' +
      '454f50495541585157454f49553b206d61782d6167653d333630303b2076' +
      '657273696f6e3d31',
     ':status: 200'#10'cache-control: private'#10'date: Mon, 21 Oct 2013 20:13:22 GMT'#10 +
      'location: https://www.example.com'#10'content-encoding: gzip'#10 +
      'set-cookie: foo=ASDJKHQKBZXOQWEOPIUAXQWEOIU; max-age=3600; version=1'#10,
     '215'));
  C6_ResponseExamplesWithHuffmanEncoding: array[0..2, 0..2] of RawByteString = (
    ('4803333032580770726976617465611d4d6f6e2c203231204f6374203230' +
      '31332032303a31333a323120474d546e1768747470733a2f2f7777772e65' +
      '78616d706c652e636f6d',
     ':status: 302'#10'cache-control: private'#10'date: Mon, 21 Oct 2013 20:13:21 GMT'#10 +
      'location: https://www.example.com'#10,
     '222'),
    ('4803333037c1c0bf',
     ':status: 307'#10'cache-control: private'#10'date: Mon, 21 Oct 2013 20:13:21 GMT'#10 +
      'location: https://www.example.com'#10,
     '222'),
    ('88c1611d4d6f6e2c203231204f637420323031332032303a31333a323220' +
      '474d54c05a04677a69707738666f6f3d4153444a4b48514b425a584f5157' +
      '454f50495541585157454f49553b206d61782d6167653d333630303b2076' +
      '657273696f6e3d31',
     ':status: 200'#10'cache-control: private'#10'date: Mon, 21 Oct 2013 20:13:22 GMT'#10 +
      'location: https://www.example.com'#10'content-encoding: gzip'#10 +
      'set-cookie: foo=ASDJKHQKBZXOQWEOPIUAXQWEOIU; max-age=3600; version=1'#10,
     '215'));
