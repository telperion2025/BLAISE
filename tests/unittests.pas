{ unittests - all unit tests in one program: unittests [part of a name ...]
  Copyright (c) 2026 telperion2025. BSD licence, see LICENSE. }
program unittests;

{$mode delphi}{$H+}

uses blaise.testing, platform_unittest, scoped_refptr_unittest;

begin
  platform_unittest.RegisterTests;
  scoped_refptr_unittest.RegisterTests;
  RUN_ALL_TESTS;
end.
