import 'package:flutter/material.dart';

import '../../data/training_cloud.dart';
import '../../l10n/generated/app_localizations.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, this.service, this.active = true});

  final AccountService? service;
  final bool active;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _email = TextEditingController();
  final _code = TextEditingController();
  String? _pendingEmail;
  TrainingAccount? _account;
  bool _busy = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    if (widget.active) _load();
  }

  @override
  void didUpdateWidget(ProfileScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active && _pendingEmail == null) _load();
  }

  Future<void> _load() async {
    final service = widget.service;
    if (service == null || _busy) return;
    setState(() => _busy = true);
    try {
      final account = await service.account();
      if (mounted) setState(() => _account = account);
    } on Exception {
      if (mounted) {
        setState(() => _account = const TrainingAccount(AccountKind.offline));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submit() async {
    final email = _pendingEmail ?? _email.text.trim();
    final code = _code.text.trim();
    final verifying = _pendingEmail != null;
    if (email.isEmpty || (verifying && code.isEmpty)) {
      setState(() => _failed = true);
      return;
    }
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      if (verifying) {
        final account = await widget.service!.verifyEmailCode(email, code);
        if (!mounted) return;
        _email.clear();
        _code.clear();
        setState(() {
          _account = account;
          _pendingEmail = null;
        });
      } else {
        await widget.service!.requestEmailCode(email);
        if (mounted) setState(() => _pendingEmail = email);
      }
    } on Exception {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final account = _account;
    final kind = account?.kind ?? AccountKind.offline;
    final pending = _pendingEmail;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(text.profileTitle, style: theme.textTheme.headlineMedium),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(text.accountTitle, style: theme.textTheme.titleLarge),
                    const SizedBox(height: 8),
                    if (_busy && account == null)
                      const LinearProgressIndicator()
                    else ...[
                      Text(switch (kind) {
                        AccountKind.offline => text.accountOffline,
                        AccountKind.anonymous => text.accountAnonymous,
                        AccountKind.linked => text.accountLinked,
                      }, style: theme.textTheme.titleMedium),
                      const SizedBox(height: 6),
                      if (kind == AccountKind.offline) ...[
                        Text(text.accountOfflineDetail),
                        if (widget.service != null)
                          TextButton(
                            onPressed: _busy ? null : _load,
                            child: Text(text.retryAction),
                          ),
                      ] else if (kind == AccountKind.linked)
                        if (account?.email case final email?) Text(email),
                      if (kind == AccountKind.anonymous) ...[
                        Text(
                          pending == null
                              ? text.accountAnonymousDetail
                              : text.accountCodePrompt(pending),
                        ),
                        const SizedBox(height: 12),
                        if (pending == null)
                          TextField(
                            controller: _email,
                            enabled: !_busy,
                            keyboardType: TextInputType.emailAddress,
                            autofillHints: const [AutofillHints.email],
                            decoration: InputDecoration(
                              labelText: text.accountEmail,
                            ),
                          )
                        else
                          TextField(
                            controller: _code,
                            enabled: !_busy,
                            keyboardType: TextInputType.number,
                            autofillHints: const [AutofillHints.oneTimeCode],
                            decoration: InputDecoration(
                              labelText: text.accountCode,
                            ),
                          ),
                        const SizedBox(height: 12),
                        if (_failed)
                          Text(
                            pending == null
                                ? text.accountRequestError
                                : text.accountVerifyError,
                          ),
                        FilledButton(
                          onPressed: _busy ? null : _submit,
                          child: Text(
                            pending == null
                                ? text.accountSendCode
                                : text.accountVerify,
                          ),
                        ),
                        if (pending != null)
                          TextButton(
                            onPressed: _busy
                                ? null
                                : () {
                                    _code.clear();
                                    setState(() {
                                      _pendingEmail = null;
                                      _failed = false;
                                    });
                                  },
                            child: Text(text.accountChangeEmail),
                          ),
                      ],
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
