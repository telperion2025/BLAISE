{ brotli_unittest - Chromium has no tests of Brotli itself, only of what uses
  it, so these are not the original's. They have what Brotli as Chromium has it,
  third_party/brotli of 150.0.7871.323 made with a C compiler, says to the same
  input. Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What was compressed is this project's own README.md and docs/conventions.md, as
  they were when this was written, and in the last stream numbers without
  order. }
unit brotli_unittest;

{$mode delphi}{$H+}{$Q-}{$R-}{$pointermath on}

interface

procedure RegisterTests;

implementation

uses SysUtils, base.base64, base.containers.span, base.strings.string_view, brotli.common, brotli.decode, zlib.zutil,
  blaise.testing;

type
  TStream = record
    What: string;
    { of what comes out }
    Size: Integer;
    Crc: LongWord;
    { of what comes out for each byte of it with one bit wrong }
    DamagedCrc: LongWord;
    Data: string;
  end;

const
  { these are the numbers of kStreams }
  kBest = 0;
  kInPieces = 1;
  kLargeWindow = 2;
  kWithDictionary = 3;
  kNotCompressed = 4;

  kStreams: array[0..4] of TStream = (
    (What: 'the best, in a window of 1 KB'; Size: 7620; Crc: $2EF556E7; DamagedCrc: $0526B320;
      Data:
      'oRjuAGBdwJNR7K9DohaLMje1dQa9sHUMsCofT6xW4GsZCc+nbfW/qR4m+QMtnAWzzG2yNeLVmWRJBZA6k2yraqm5N0RkMW1n0A0W4MWC5bQq' +
      'J4kqm0cs1m508tz9yl/lAwPtMxJurO5m/2swkJ29OrdUaRY4iKC0hpslC8O5kLJB+JJpnPn1arU7rDCV+zAgCMnS97p/F2oNRuOqpNU5zayf' +
      's7b/LM4MxmVLtuEtEaTOR2Q5R4g/hua3f84MRcEX8VQwve8c1Z6d+qGw6P5wa81L3+rYDqMHxROS80fUnJp//eJKLLO+plIpQfuCHGTOobai' +
      '6GRwHlsDwYj5jOiRrODYTOtjYlYDwB4Y96Nf4Ba85xGDJOuTGmlpVv+LlnN9txpYDU0ec8F9Gcp3wOFHzuSfHnKB/4yrTh3kx2ohFdSCAOH2' +
      '71YMs7F0l+CBAQXCvK8IjcTKwv4AfSJkDwps1L/VLrRwIXKDlorNWEmU7NPB4NTr6bDcOvGrhb1W0gFnvOitRtgfzzsDpoodghbz1CsHvUnV' +
      'GOXGtzcgjnxn5xSbMmOFTPHqBef+MZPlwikUsMtCBv7JdZip4CMnw9rQXrDj7vEFJvFsDP+aSqJ8NoxIGv7881SdiZgvMmaeoOwQFFb+lZ1K' +
      'zqmykwfzbMQDb6UAC076P9mAnH0Kqmyz4Og9z3meSZswYvjzeISxafBjQOs9JPa7PSDSBKlQnvQC75rfh32ZrQvsArWVP8u4vs39SDFShTyg' +
      '4E6rJvyigOEQTAETIICCYDXdWuyh/3UTm5lYG12jYsTyRo1EDdEIX1Ob4D8Vcxyjvr3VxFDB/DbYhmGr5GmqY33S2BMMKzigwafrAWL+OjMA' +
      'r++EP+oCaw7i446rCoMRfW0kAw8JVVBAFDUY/lD1PA1773dwgZROpYAHbPr9kjLWRcHg+Mkn6L/u7vlDspOhZ/LD0vh45Flgkrx+jO/I9+uV' +
      'kQxZVeM0z168uY27MyrBmjxK3R2//7iRClrO9d1qYHkwEhsMzG7E2EG00AfZVEHWC5EyQk2xWLDlPY78p5P16V/tuXNJqUz7KmRHeDdRSTtz' +
      'kzn8+xPqfiORF4zEBSTEwv9C2F+Css/ASigFHMx8ozDGjWUqUJQGTxPVUpy/7NHyyU/q+PxY0W08jXcGyaUpDNG92VwyR2NHGyQbqFFNyOUT' +
      'sv1EuQotu0lY6b54p+WVlB70U0pFNQZtAIXkv6Y/vJCyFNLFOPECHRwGCGuGEm1iNMdrHpL/Gl9Ns5UpYEIVgHOFtwqFaQdEAbmBQk5GsxIz' +
      'sMZucu1WmMSzMfzrtyTwIXmKGDNPLo70wtgFwf4JMb1+iCWcneCAwai1oo9IVmuQN/1NKNq3YddSVQohNNFncwjgIHEwJxk4mkA5qBxLHAM8' +
      'ZJRFa5Jat6i2cCI3JtFvSoiH4AEyemGj2Blj+0gadc1CoPMZAnB4Dtf/zhpJt+o5bnIdkZxqbi2zhz8TJqiIy8hmnnfw0LNO88D6RuWlbX1C' +
      'LQgag7UsGU9fhDHMiqJkm+VQF81C7hpSqT6AxLvJGGvsF+gQhUkVOrES5ubqZIIkrZP5OJW9JGr0BovktxkjYabiiQkzwDUv6FQ6m36x+Zta' +
      'zvXdamCbbOg+wi3XQSxFJLa8luY1yP5Pad6VEhCqOZyuE637kX4vomz0U5ZCfKntQVo4/jGKPrfeqRALCNcn+aityOrjzOY+KB/IyIpYaAG8' +
      '0FikhwL3vyieoVsumSCaSyj/DKaIozEQxK3BCC70/8BeHl4kVGMpzRWVxaznm1ifJY7dXyQVwAvYunY5nhg4e+GFM/mnJ08vEzy9SLEh8S2W' +
      'vnhfBK6nAhruy05/HPJlti5ug6guCEyUYIt077Q3trYwZqCxXlDmbYL1G7yMZy4BOWr1WwgWKstVr3Qc4vSmgyZPL515l4AblVxtyrTDy2g3' +
      '3kez/JkFiZVkui2nHf3EbkWT8bPpEmFzuvBTDBUVSNsWfAdiKYHJ3xGt49KpISwKqAbyXk2y4hOy/Vy5Ci27SVjjmQvoPkfS8Fsi5u/Hw3PD' +
      'PUQIAx+SpyjmUeXPYwZDhFiC8dhE8ndKqB6p/7wfASGQYXchXcd8s/RdHKjTJvZIYydgQRm/9s1LxowIxyGy2PPz7OJD0ERS9s08wbBCTSxx' +
      'DDildGW/6LqIRK6zgxo0CDnjcF1DN0wh/xfnMyoDNs8Twq9GBlsk+TvWOBvEYqXlTza2fa3/X5wED50RZ3MFxXcoOjNfCwufq1ChS5BIYHno' +
      'q5CnCp7FO5MMDU7VkR9WJo8KCKw3rac7YjOgVATrYhy5HGuy8CX0d/RIoQMa9eBi2P5KxQeNf5dj11JVcgfCowYV5plleVFZa52sWJU2X8AN' +
      'JvFsDP/ilrdCeK/4GIowns88xMpgCXIzxepaBRnK4tUEhdrQJPptAPhmN/m4/WFl7gANwm9gPxAE+9gtFP9BR0N0D/QYaFVpekQBogayYZB9' +
      'DZmq6JvGJDk+gagGmGwAo/BLw3CvgmtONVCOJQmKnpxsAC2wX5PwBf/duU/2RzyRon8F9Mo5UkPRTMoGgVHL8eJMli5Y/TsvWHhQAwKUIUNO' +
      '9ds2+XcZOgFqrqh8LUlOGNd0XGFi3eqwHDIMZSDCBkFC40r3fXIrWHNHwqfvZ/T3OK3H6kYPsxYMcFo7J9IACoJ5B7ssLY+2vKJCFnfcRQKq' +
      'EJNmQ7bpe++TNxf8ovpxopp9UZliSYD7th/jXCLNVDtarDSiMxDFJTAf+BadJPQJEhPeiMio6O8Ig/A7aAbjyaMVYvjSDhDCkJpoOLKw/mVY' +
      'ZM0C30kiPTlgiGLVimH500QHIZJ+R+ONE3nh1K+XblWj99JYvC6Fludia3ejjd2iPS0xVErOdB/1n4o9UVmWtwgWDkoeDYFYVgI2xOBHfw3q' +
      '6GDSafm4TdyXE0CvQIbCGolkYGeiHxOJ4LROYd6QMWEe5q0waqqVT5QuG4NqWHOhQheMOJLJD50WzEJBF1B5eAT2R1U94IIBuktwuCYajNiu' +
      'jeSS2bPpDQin8x5w6tJTTqEwIYEoIAe3XBzUD7pQnNeIVbT2POqqQFcLgiFuxxVUu3I91fwDQBOgJB6PTZJKw43sxGm4DsjffT53AEiVjv0G' +
      '2WmyPa0/PJIDdpe7x0+YRKwXSmLkQcxjfwSHXot3vQivsCapUAuFxNabwMA/5DHsgEqSVmkb9SCg6xEOZLu+XIWW3ST+wgKMTgmDrdHkR5SM' +
      'Al79SJIlJke3UIaht/YfyEQiLrnIUXkAzeYHmRIdsvQCCbC2yksw72A1q2TReCpGHyo/P/rRDL6QLfAZnn92X/040QkD6rsOjZMLw9/VERtT' +
      'PH6PyjaxdNajfdSxw4AWkdTt2T3tmnUVnit0f/p7gi4g8Lx8kRJHk4nsyhrgcyvRpfWpsGtTiVlD/7dbtWtOajHIQXH0B4mp2P4oNkDb5zbs' +
      'l2vcb38812thDiptlruIPDQsv8RdcH6cAg9VYUYhYBWzp76kNPFacSvixe/zfxifItnyFKHbVdWaNkyLy64joy55JchA1UzhSHdYstDZELz1' +
      '2U0TzCJhrKdi8boYDf+7n6djv22TWgUiH0iz9S6Bv/ssPZgdNwlQK1/z2lnF4E2eKSWDF9Qa/dfOubSDwGCTg6e3amjizB8wLA9dIOhUEj5j' +
      '5C/RhFoa3QW4y5QvoDlWCj2FwAMlpKbM+9XpsBI/ei8MhiVks1AIn8RBuCz9xamXiNoCpBpoxdbhl/RgfVuSJ5vQJUQPN7cXWmcAuTUFh16j' +
      'zhHNG4AA0CarsjRjCczkmDlGKJt+QSNlz65ZemH7OWW0nOu71cAeKFxIDaHbxHW4bCg61E4T4HUjak5txvjPiDBbOhWmDXmuF0jNj46tkTm9' +
      'b/LNqYUba176Vsc2C1pNO2nk8T7GqTF0kbSov7Cb53FgzhoJljgGO8Vzj+Ku4wPX9SnFUzo='),
    (What: 'in pieces, with metadata between them'; Size: 2600; Crc: $E50A1B0D; DamagedCrc: $BECB770E;
      Data:
      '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'),
    (What: 'a large window'; Size: 900; Crc: $AEFE862D; DamagedCrc: $FA559C0B;
      Data:
      'EVkMDgAQeP5n8+tpqvvFCVmT6otYtcxhXhIiMIfH+sz/NfUK8FBOLTpGlZh2eKKz/2aHi1QabjaePz8xMFyDeu1KqD+L0LMLDhbpmrFYVHU9' +
      '0Sj7k5IX8efi0LNKrI7t7RMpUnxNVFoJsZUWJ2n/ZcaZnLa36U3Pe4dbNDJf4unLhgK9vFh+zhzYFalS4jNkhdqAQuZioA+9i/hLiKMG9uJ0' +
      '/W7MfoyO7LFrpuejQyExPTa3anm4uLdAIVGLEpkS+sRBmb3cE/J8HtM4wQT1Qi1oXP7OognX9zNvUfTZoc/9+06kbfb5+xjyootzaWkq5WdC' +
      'uF2WXxJqLuiqZfEGSMOTvVjoS+9U89wKYnqA0FZij9zIQVRFcR1zORby7+R4TDXODwSkb6SMjzhbbcfAYZ3emJUVwrvrCGLM3v2B1ekv31AR' +
      '/MXp/uHV/aFPHexH/3ByencwuNm9e3h1i9ZLRAZhNIdNSbYrg9u7zqxwkn+zv7OD552ectN8S0bmJMz1Z0dx/gjISs14z5gBu/xMsXL/5jGK' +
      'PJBnUMcUWYKSWPXMMniny3rxDY95dYgVZWijz9ofRUZdLW7izzn2LgRPGr2yV8ysmCM62Yv7yGsJw6sAeWcG7M//5YADx38sUwtVtCpmfki8' +
      'ukG1pg8ebf9ACT7KhTma5lcNFzxwPE8yHGQA'),
    (What: 'with two texts attached'; Size: 5603; Crc: $EC54A7A3; DamagedCrc: $7FDFE5DC;
      Data:
      'E+IV4MUNxvYGjEzGCFMEPMXzE0Y3mpahvUFDu9QNbU9paNOPQevSG1otWdBynoYWzAk0B8mgGR0KTcg3NP5xBA=='),
    (What: 'what cannot be made smaller'; Size: 1200; Crc: $0F744030; DamagedCrc: $593F5042;
      Data:
      '4pUAgAzATWtwk83mgw0q7RQNbnyfDY1wUnq7fNOGjJwFE1/EAcc4TnU90eTsbOMMGuOFDR50sYI2Yyr2hbV12PhabYwOoQLyl68IfVPNDgrS' +
      'yMR4f0j5q4BeR2sPwbGpxwwuql+6F+7kb2kd+rDpM4jHWiuNQvIFmluaJXBlDz2TcFj5Cp1A0mbOeI5iTdkcD940PYgACe5rvPf//GA8Y4kh' +
      'F49UNHeDOSARG5dIxjhJDQjUxJUSapomemPvXSvYMZWFUW89d7R4bn7xdwwRYFd5RVNOwRG3YzlTrxbKiuiUXdbu0lBqiCzrHt67JodSW8O4' +
      '3/xW/tgXQO1JlSkfPlNbF9O3l5wObrKS1rS9KuaieTFtHPQyN1HyCB1tSNYj8JhaNL1m5GqO17CtCPKxsy50+OmmK1lOojED9TSUKTMbGuGk' +
      '9Hb5oocFSLxHL8V+247wPaAAS2NT0K9FpPt5bhGacnNhlg4NZjVQbNyeec3TEXFSEuBpKsH9nOsgNiKon5F0sVzZkXniV8Hz+VdpuOOKDwM0' +
      'ZzP62+LaFO6LZ843weSfq+Jyj3bob5z58oI0Y3fkn9iz10jFBN0kyqu6cMeSGDS3uW5oFCJnL3pyoDMmx3e/lJ37g5ee80fPaMJUSWySRFez' +
      'TME35GsIeLxMZpcxaqxjxXF6LPn0rPMp4Mlc711IJIh1qVgiiK7mSl4fBx7vfCDGzKoewoApBXA8+mFNrZk0LWQyxINfuZXw1VluwP7naGdC' +
      'xVGJt9jE/2a9KhN0nY7RHosmwR1emzByz+YvB1LPiSMauwrL5uMFuwnws6FECcacaQzLH+gOBeQEjGzLq5c02JjgBWMhYxqr2bXDXJTidwEE' +
      'P5emiZ+Y1PlDVYewZsinPkWq2dHAckhgTWAgXgRHeLgZjyELznI7JQ5L+MYNeFm/zQ02JKaYx9G7/Be92tPLMT+ga/qHturvg4eWyb1HAupp' +
      '3fqkJW2nNnd9Q3iDTwDcWcUNvsHghBHVuxGpO7sk4fY6p2e6raRzSeXGdz9R9t7WTJAFK6SSUOGogiSh/vQPv+6gU9OilqEWxAUropWs5l1R' +
      'ZE8GmACuBuRD3lRirWXNDJr/B/CyPSzKtqnL2iZQSGZ0+G6CPFOu9K+K8Tbo9a3oXKWdIqsH871eh76KCX3/kDEUWM4HG729EMp+GEBmjoTv' +
      'PXLXPYj3QcwF64aYGusAn7h6tUHb8cyd9afu2GuxNh2d//2qtkDmkOlOfnoUXaU1vGIRMHyTsCLmZ1A6BlzBw1zIxt8/ybc02MWr2J/vBC4U' +
      'fPSd2VxoXWAkmaWyeozzMoZufLyfesZmsV0pYQKRCSEeDcd265SyZBhNv+9L2d16f7z4sNZkGwA='));

var
  { what the streams are, and what kBest gives, which kWithDictionary needs }
  Streams: array[0..4] of TByteArray;
  Text: TByteArray;
  MetadataSize, MetadataPieces: SizeUInt;

{ a decoder that is ready for this stream }
function Decoder(Stream: Integer): PBrotliDecoderState;
var
  Half: SizeInt;
begin
  Result := BrotliDecoderCreateInstance(nil, nil, nil);
  { it does nothing to the other streams }
  EXPECT_TRUE(BrotliDecoderSetParameter(Result, BROTLI_DECODER_PARAM_LARGE_WINDOW, 1));
  { the text has to be known to it, in the same two parts as when it was
    compressed }
  if Stream = kWithDictionary then
  begin
    Half := Length(Text) div 3;
    EXPECT_TRUE(BrotliDecoderAttachDictionary(Result, BROTLI_SHARED_DICTIONARY_RAW, Half, @Text[0]));
    EXPECT_TRUE(BrotliDecoderAttachDictionary(Result, BROTLI_SHARED_DICTIONARY_RAW, Length(Text) - Half, @Text[Half]));
  end;
end;

{ Fills Streams and Text. }
procedure ReadStreams;
var
  i: Integer;
  Size: SizeUInt;
begin
  if Text <> nil then
    Exit;
  for i := 0 to High(kStreams) do
    EXPECT_TRUE(Base64Decode(SV(kStreams[i].Data), Streams[i]));
  SetLength(Text, kStreams[kBest].Size);
  Size := Length(Text);
  EXPECT_EQ(Ord(BROTLI_DECODER_RESULT_SUCCESS),
    Ord(BrotliDecoderDecompress(Length(Streams[kBest]), @Streams[kBest][0], Size, @Text[0])));
  EXPECT_EQ(kStreams[kBest].Size, Size);
end;

{ the right length and the right bytes, of which only the checksum is kept }
procedure ExpectOutput(Stream: Integer; const Output: TByteArray; Size: SizeUInt; const What: string);
begin
  EXPECT_EQ(kStreams[Stream].Size, Size, What);
  EXPECT_EQ(kStreams[Stream].Crc, crc32(0, @Output[0], Size), What);
end;

{ the tables that every stream needs, compared by their checksums }
procedure Tables;
const
  { of one, two and three bytes a letter, for what makes them into capitals }
  kWords: array[0..2] of RawByteString = (
    'timedown', #$C3#$A9't'#$C3#$A9' a'#$C3#$A9, #$E0#$A4#$B5#$E0#$A4#$BF#$E0#$A4#$9C);
  kMaxDistances: array[0..2] of LongWord = (BROTLI_MAX_ALLOWED_DISTANCE, 1 shl 20 - BROTLI_WINDOW_GAP, 100);
var
  Changed: array[0..63] of Byte;
  Crc, Sum, Postfix, Direct, Distance: LongWord;
  i: Integer;
  Word: RawByteString;
  Limit: BrotliDistanceCodeLimit;
begin
  EXPECT_EQ(122784, BrotliGetDictionary.data_size);
  EXPECT_EQ($5136CB04, crc32(0, BrotliGetDictionary.data, BrotliGetDictionary.data_size));
  EXPECT_EQ($6C1497B8, crc32(0, @_kBrotliContextLookupTable, SizeOf(_kBrotliContextLookupTable)));

  { all ways to change a word of the dictionary }
  Crc := 0;
  for i := 0 to BROTLI_NUM_TRANSFORMS - 1 do
    for Word in kWords do
      Crc := crc32(Crc, @Changed,
        BrotliTransformDictionaryWord(@Changed, PByte(PAnsiChar(Word)), Length(Word), i));
  EXPECT_EQ($CE092876, Crc);

  { how many codes there are for distances, for all settings }
  Sum := 0;
  for Distance in kMaxDistances do
    for Postfix := 0 to 3 do
      for Direct := 0 to 15 do
      begin
        Limit := BrotliCalculateDistanceCodeLimit(Distance, Postfix, Direct shl Postfix);
        Sum := Sum * 31 + Limit.max_alphabet_size;
        Sum := Sum * 31 + Limit.max_distance;
      end;
  EXPECT_EQ($53509656, Sum);
end;

{ InputPiece and OutputPiece say how many bytes there are at a time. }
procedure ReadInPieces(Stream: Integer; InputPiece, OutputPiece: SizeUInt);
var
  State: PBrotliDecoderState;
  Output: TByteArray;
  Input, Out_: PByte;
  Left, InputSize, OutputSize, Total: SizeUInt;
  What: string;
  Status: BrotliDecoderResult;
begin
  What := kStreams[Stream].What + ', ' + IntToStr(InputPiece) + ' and ' + IntToStr(OutputPiece) + ' at a time';
  State := Decoder(Stream);
  EXPECT_FALSE(BrotliDecoderIsUsed(State), What);
  { one byte more than there should be, to see if too much comes out }
  Output := nil;
  SetLength(Output, kStreams[Stream].Size + 1);
  Input := @Streams[Stream][0];
  Left := Length(Streams[Stream]);
  InputSize := 0;
  Out_ := @Output[0];
  Total := 0;
  Status := BROTLI_DECODER_RESULT_NEEDS_MORE_INPUT;
  repeat
    { the decoder says when it wants more, and must have used up the last
      piece }
    if Status = BROTLI_DECODER_RESULT_NEEDS_MORE_INPUT then
    begin
      EXPECT_EQ(0, InputSize, What);
      if Left = 0 then
        Break;
      InputSize := InputPiece;
      if InputSize > Left then
        InputSize := Left;
      Dec(Left, InputSize);
    end;
    { never more than there is room for }
    OutputSize := OutputPiece;
    if OutputSize > SizeUInt(Length(Output)) - Total then
      OutputSize := SizeUInt(Length(Output)) - Total;
    Status := BrotliDecoderDecompressStream(State, @InputSize, @Input, @OutputSize, @Out_, @Total);
    { the count and the place must agree }
    EXPECT_EQ(Out_ - @Output[0], Total, What);
  until Status in [BROTLI_DECODER_RESULT_ERROR, BROTLI_DECODER_RESULT_SUCCESS];
  EXPECT_EQ(Ord(BROTLI_DECODER_RESULT_SUCCESS), Ord(Status), What);
  { nothing is left over }
  EXPECT_EQ(0, Left + InputSize, What);
  EXPECT_TRUE(BrotliDecoderIsUsed(State), What);
  EXPECT_TRUE(BrotliDecoderIsFinished(State), What);
  ExpectOutput(Stream, Output, Total, What);
  BrotliDecoderDestroyInstance(State);
end;

{ all at once }
procedure Whole;
var
  i: Integer;
begin
  ReadStreams;
  for i := 0 to High(kStreams) do
    ReadInPieces(i, 1 shl 20, 1 shl 20);
end;

{ the smallest pieces there are, and some that fit nothing }
procedure InPieces;
var
  i: Integer;
begin
  ReadStreams;
  for i := 0 to High(kStreams) do
  begin
    ReadInPieces(i, 1, 1);
    ReadInPieces(i, 7, 1 shl 20);
    ReadInPieces(i, 1 shl 20, 100);
    ReadInPieces(i, 100, 33);
  end;
end;

{ without a buffer of one's own: the decoder keeps what it has, and hands it
  out }
procedure TakeOutput;
var
  i: Integer;
  State: PBrotliDecoderState;
  Input, Piece: PByte;
  InputSize, NoRoom, Size, Total: SizeUInt;
  Output: TByteArray;
begin
  ReadStreams;
  for i := 0 to High(kStreams) do
  begin
    State := Decoder(i);
    Output := nil;
    SetLength(Output, kStreams[i].Size);
    Total := 0;
    Input := @Streams[i][0];
    InputSize := Length(Streams[i]);
    { no room at all, so that it stops as soon as there is something }
    NoRoom := 0;
    while BrotliDecoderDecompressStream(State, @InputSize, @Input, @NoRoom, nil, nil) =
      BROTLI_DECODER_RESULT_NEEDS_MORE_OUTPUT do
    begin
      EXPECT_TRUE(BrotliDecoderHasMoreOutput(State));
      Size := 500;
      Piece := BrotliDecoderTakeOutput(State, Size);
      EXPECT_TRUE((Size > 0) and (Size <= 500) and (Total + Size <= SizeUInt(Length(Output))));
      Move(Piece^, Output[Total], Size);
      Inc(Total, Size);
    end;
    EXPECT_TRUE(BrotliDecoderIsFinished(State), kStreams[i].What);
    ExpectOutput(i, Output, Total, kStreams[i].What);
    BrotliDecoderDestroyInstance(State);
  end;
end;

{ Each byte in turn has one bit wrong. The result, the error and what came out
  until then have to be those of the original. }
procedure Damaged;
var
  i, j: Integer;
  State: PBrotliDecoderState;
  Input, Out_: PByte;
  InputSize, OutputSize: SizeUInt;
  Output: TByteArray;
  Outcome: array[0..1] of Byte;
  Crc: LongWord;
begin
  ReadStreams;
  Output := nil;
  SetLength(Output, 1 shl 20);
  for i := 0 to High(kStreams) do
  begin
    Crc := 0;
    for j := 0 to High(Streams[i]) do
    begin
      { one bit is changed here, and put back below }
      Streams[i][j] := Streams[i][j] xor (1 shl (j and 7));
      State := Decoder(i);
      Input := @Streams[i][0];
      InputSize := Length(Streams[i]);
      Out_ := @Output[0];
      OutputSize := Length(Output);
      { how it ends counts as well as what came out }
      Outcome[0] := Ord(BrotliDecoderDecompressStream(State, @InputSize, @Input, @OutputSize, @Out_, nil));
      Outcome[1] := Byte(BrotliDecoderGetErrorCode(State));
      Crc := crc32(Crc, @Outcome, 2);
      if Out_ > @Output[0] then
        Crc := crc32(Crc, @Output[0], Out_ - @Output[0]);
      BrotliDecoderDestroyInstance(State);
      Streams[i][j] := Streams[i][j] xor (1 shl (j and 7));
    end;
    EXPECT_EQ(kStreams[i].DamagedCrc, Crc, kStreams[i].What);
  end;
end;

{ called once for each piece, with its length }
procedure MetadataStart(Opaque: Pointer; Size: SizeUInt);
begin
  EXPECT_TRUE(Opaque = @MetadataSize);
  Inc(MetadataSize, Size);
end;

{ called with the bytes, which may come in several parts }
procedure MetadataChunk(Opaque: Pointer; Data: PByte; Size: SizeUInt);
begin
  EXPECT_TRUE(Opaque = @MetadataSize);
  Inc(MetadataPieces, Size);
end;

{ what is not part of the text can be had separately }
procedure Metadata;
var
  State: PBrotliDecoderState;
  Input, Out_: PByte;
  InputSize, OutputSize: SizeUInt;
  Output: TByteArray;
begin
  ReadStreams;
  MetadataSize := 0;
  MetadataPieces := 0;
  State := Decoder(kInPieces);
  BrotliDecoderSetMetadataCallbacks(State, @MetadataStart, @MetadataChunk, @MetadataSize);
  Input := @Streams[kInPieces][0];
  InputSize := Length(Streams[kInPieces]);
  Output := nil;
  SetLength(Output, kStreams[kInPieces].Size);
  Out_ := @Output[0];
  OutputSize := Length(Output);
  EXPECT_EQ(Ord(BROTLI_DECODER_RESULT_SUCCESS),
    Ord(BrotliDecoderDecompressStream(State, @InputSize, @Input, @OutputSize, @Out_, nil)));
  { 11 bytes after the first piece, and 33 after the third }
  EXPECT_EQ(44, MetadataSize);
  EXPECT_EQ(44, MetadataPieces);
  BrotliDecoderDestroyInstance(State);
end;

{ what must not work }
procedure Refused;
var
  State: PBrotliDecoderState;
  Input, Out_: PByte;
  InputSize, OutputSize: SizeUInt;
  Output: array[0..999] of Byte;
  i: Integer;
begin
  ReadStreams;
  { a large window that was not asked for }
  State := BrotliDecoderCreateInstance(nil, nil, nil);
  Input := @Streams[kLargeWindow][0];
  InputSize := Length(Streams[kLargeWindow]);
  Out_ := @Output;
  OutputSize := SizeOf(Output);
  EXPECT_EQ(Ord(BROTLI_DECODER_RESULT_ERROR),
    Ord(BrotliDecoderDecompressStream(State, @InputSize, @Input, @OutputSize, @Out_, nil)));
  EXPECT_EQ(BROTLI_DECODER_ERROR_FORMAT_WINDOW_BITS, BrotliDecoderGetErrorCode(State));
  EXPECT_EQ(Z('_ERROR_FORMAT_WINDOW_BITS'), Z(BrotliDecoderErrorString(BrotliDecoderGetErrorCode(State))));
  BrotliDecoderDestroyInstance(State);

  { too late, for it has begun }
  State := Decoder(kInPieces);
  Input := @Streams[kInPieces][0];
  InputSize := 100;
  EXPECT_EQ(Ord(BROTLI_DECODER_RESULT_NEEDS_MORE_INPUT),
    Ord(BrotliDecoderDecompressStream(State, @InputSize, @Input, @OutputSize, @Out_, nil)));
  EXPECT_FALSE(BrotliDecoderAttachDictionary(State, BROTLI_SHARED_DICTIONARY_RAW, Length(Text), @Text[0]));
  EXPECT_FALSE(BrotliDecoderSetParameter(State, BROTLI_DECODER_PARAM_LARGE_WINDOW, 1));
  BrotliDecoderDestroyInstance(State);

  { room, but nowhere }
  State := BrotliDecoderCreateInstance(nil, nil, nil);
  EXPECT_EQ(Ord(BROTLI_DECODER_RESULT_ERROR),
    Ord(BrotliDecoderDecompressStream(State, @InputSize, @Input, @OutputSize, nil, nil)));
  EXPECT_EQ(BROTLI_DECODER_ERROR_INVALID_ARGUMENTS, BrotliDecoderGetErrorCode(State));
  BrotliDecoderDestroyInstance(State);

  { 15 texts at most, and only plain ones }
  State := BrotliDecoderCreateInstance(nil, nil, nil);
  EXPECT_FALSE(BrotliDecoderAttachDictionary(State, BROTLI_SHARED_DICTIONARY_SERIALIZED, Length(Text), @Text[0]));
  for i := 1 to 15 do
    EXPECT_TRUE(BrotliDecoderAttachDictionary(State, BROTLI_SHARED_DICTIONARY_RAW, 10, @Text[0]));
  EXPECT_FALSE(BrotliDecoderAttachDictionary(State, BROTLI_SHARED_DICTIONARY_RAW, 10, @Text[0]));
  BrotliDecoderDestroyInstance(State);
end;

procedure RegisterTests;
begin
  TEST('BrotliTest', 'Tables', @Tables);
  TEST('BrotliTest', 'Whole', @Whole);
  TEST('BrotliTest', 'InPieces', @InPieces);
  TEST('BrotliTest', 'TakeOutput', @TakeOutput);
  TEST('BrotliTest', 'Damaged', @Damaged);
  TEST('BrotliTest', 'Metadata', @Metadata);
  TEST('BrotliTest', 'Refused', @Refused);
end;

end.
