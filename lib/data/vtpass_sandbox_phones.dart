import 'package:flutter/foundation.dart';

const _allowSandboxTestPhones = bool.fromEnvironment(
  'ALLOW_SANDBOX_TEST_PHONES',
  defaultValue: false,
);

const _vtpassSandboxScenarioPhones = {
  '08011111111',
  '201000000000',
  '500000000000',
  '400000000000',
  '300000000000',
};

bool isAllowedVtpassSandboxScenarioPhone(
  String value, {
  bool allowSandboxTestPhones = _allowSandboxTestPhones,
  bool isReleaseBuild = kReleaseMode,
}) {
  final phone = value.replaceAll(RegExp(r'\s+'), '');
  return allowSandboxTestPhones &&
      !isReleaseBuild &&
      _vtpassSandboxScenarioPhones.contains(phone);
}

bool isValidPurchasePhone(String value) {
  final phone = value.replaceAll(RegExp(r'\s+'), '');
  if (_vtpassSandboxScenarioPhones.contains(phone)) {
    return isAllowedVtpassSandboxScenarioPhone(phone);
  }
  return RegExp(r'^(?:0\d{10}|\+234\d{10})$').hasMatch(phone);
}
