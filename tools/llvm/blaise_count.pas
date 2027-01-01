{ blaise_count - for the build that counts how often each part of the program runs; see tools/train.sh. The compiler is
  told to load it with every program (-Fa), and nothing else knows of it.
  Pascal version copyright (c) 2026 telperion2025. BSD licence, see LICENSE. }
unit blaise_count;

{$mode delphi}

interface

implementation

{ LLVM's library for this, which comes with clang. It is in C, and only in the build that counts. }
{$linklib clang_rt.profile-x86_64}

{ Opens the file that LLVM_PROFILE_FILE names and lays it over the counters. From then on the system keeps both the same.
  So nothing has to be written in the end, which a process without rights, or one that is ended by force, could not do. }
procedure __llvm_profile_initialize; cdecl; external name '__llvm_profile_initialize';

initialization
  __llvm_profile_initialize;
end.
