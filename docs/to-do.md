# To do

- [ ] Report the optimiser bug to the Free Pascal project. The text is ready in
  [reports/fpc-optimiser.md](reports/fpc-optimiser.md): open
  [a new issue](https://gitlab.com/freepascal.org/fpc/source/-/issues/new)
  with a GitLab account, take the first line as the title and the rest as the
  description. Until it is mended there, the compiler that BLAISE is built with
  has the correction from `tools/fpc.patch`.
- [ ] Report the second one, in conditions with values known when compiling, in the
  same way: [reports/fpc-range-test.md](reports/fpc-range-test.md).
- [ ] Report the third one, in calls of nested procedures on ARM, in the same way:
  [reports/fpc-nested-argument.md](reports/fpc-nested-argument.md).
- [ ] Report the fourth one, in routines that end with a call of themselves, in the same
  way: [reports/fpc-tail-call.md](reports/fpc-tail-call.md).
- [ ] Report the fifth one, in tests of a bit on ARM, in the same way:
  [reports/fpc-arm-flags.md](reports/fpc-arm-flags.md).
- On ARM, locks made of the locked operations do not hold, which is put right here in the same way:
  [reports/fpc-arm-order.md](reports/fpc-arm-order.md).
