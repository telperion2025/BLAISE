{ blaise.window_mark - tells GIOCONDA that a program has windows. Its linker marks a program that has this name in it, and
  the desktop then starts the program without a terminal. Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  It stands in a unit of its own because in the mode "delphi" the compiler does not take such a name for a variable. }
unit blaise.window_mark;

{$mode objfpc}{$H+}

interface

implementation

var
  Windowed: Byte = 1; public name 'gioconda_windowed';

end.
