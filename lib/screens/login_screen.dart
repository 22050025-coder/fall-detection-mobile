// -*- coding: utf-8 -*-
// 1. MÀN HÌNH ĐĂNG NHẬP & ĐĂNG KÝ TÀI KHOẢN GIA ĐÌNH (Firebase Authentication)

import 'package:flutter/material.dart';
import '../services/auth_service.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final AuthService _authService = AuthService();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passController = TextEditingController();
  final TextEditingController _confirmPassController = TextEditingController();

  bool _isRegisterMode = false;
  bool _isLoading = false;
  bool _obscurePass = true;
  String? _errorMsg;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passController.dispose();
    _confirmPassController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final email = _emailController.text.trim();
    final pass = _passController.text;
    final name = _nameController.text.trim();
    final confirmPass = _confirmPassController.text;

    if (email.isEmpty || pass.isEmpty) {
      setState(() => _errorMsg = 'Vui lòng nhập đầy đủ Email và Mật khẩu.');
      return;
    }

    if (_isRegisterMode) {
      if (name.isEmpty) {
        setState(() => _errorMsg = 'Vui lòng nhập tên thành viên gia đình.');
        return;
      }
      if (pass.length < 6) {
        setState(() => _errorMsg = 'Mật khẩu phải có ít nhất 6 ký tự.');
        return;
      }
      if (pass != confirmPass) {
        setState(() => _errorMsg = 'Mật khẩu nhập lại không khớp.');
        return;
      }
    }

    setState(() {
      _isLoading = true;
      _errorMsg = null;
    });

    try {
      if (_isRegisterMode) {
        final profile = await _authService.register(
          email: email,
          password: pass,
          displayName: name,
        );
        if (mounted) {
          final roleText = profile.isAdmin ? 'Admin gia đình' : 'Thành viên';
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Đăng ký thành công! Vai trò: $roleText')),
          );
        }
      } else {
        await _authService.login(email: email, password: pass);
      }
      // StreamBuilder trong main.dart sẽ tự động chuyển sang HomeScreen
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMsg = e.toString().replaceFirst('Exception: ', '');
        });
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  InputDecoration _minimalInput(
    String label,
    IconData icon, {
    String? hint,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      hintStyle: const TextStyle(color: Color(0xFF475569), fontSize: 13),
      labelStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13.5),
      prefixIcon: Icon(icon, color: const Color(0xFF64748B), size: 20),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: const Color(0xFF111827),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFF1F2937)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFF3B82F6), width: 1.4),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0B0F19),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: const Color(0xFF1D4ED8).withOpacity(0.15),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: const Color(0xFF3B82F6).withOpacity(0.35),
                    ),
                  ),
                  child: const Icon(
                    Icons.shield_outlined,
                    size: 32,
                    color: Color(0xFF60A5FA),
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'AI Care Vision',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                    letterSpacing: 0.3,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Giám sát & Cảnh báo té ngã gia đình',
                  style: TextStyle(fontSize: 13, color: Color(0xFF64748B)),
                ),
                const SizedBox(height: 24),
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: const Color(0xFF151C2C),
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: const Color(0xFF1E293B)),
                  ),
                  child: Column(
                    children: [
                      // Thanh chuyển chế độ Đăng nhập / Đăng ký
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0B0F19),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: _modeTab(
                                label: 'Đăng nhập',
                                active: !_isRegisterMode,
                                onTap: () => setState(() {
                                  _isRegisterMode = false;
                                  _errorMsg = null;
                                }),
                              ),
                            ),
                            Expanded(
                              child: _modeTab(
                                label: 'Đăng ký',
                                active: _isRegisterMode,
                                onTap: () => setState(() {
                                  _isRegisterMode = true;
                                  _errorMsg = null;
                                }),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),

                      if (_isRegisterMode) ...[
                        TextField(
                          controller: _nameController,
                          textCapitalization: TextCapitalization.words,
                          style: const TextStyle(color: Colors.white, fontSize: 14),
                          decoration: _minimalInput(
                            'Tên thành viên',
                            Icons.badge_outlined,
                            hint: 'VD: Minh Chiến / Người thân',
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],

                      TextField(
                        controller: _emailController,
                        keyboardType: TextInputType.emailAddress,
                        style: const TextStyle(color: Colors.white, fontSize: 14),
                        decoration: _minimalInput(
                          'Email',
                          Icons.email_outlined,
                          hint: 'ten@gmail.com',
                        ),
                      ),
                      const SizedBox(height: 12),

                      TextField(
                        controller: _passController,
                        obscureText: _obscurePass,
                        style: const TextStyle(color: Colors.white, fontSize: 14),
                        decoration: _minimalInput(
                          'Mật khẩu',
                          Icons.lock_outline_rounded,
                          hint: 'Tối thiểu 6 ký tự',
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscurePass
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined,
                              color: const Color(0xFF64748B),
                              size: 19,
                            ),
                            onPressed: () =>
                                setState(() => _obscurePass = !_obscurePass),
                          ),
                        ),
                      ),

                      if (_isRegisterMode) ...[
                        const SizedBox(height: 12),
                        TextField(
                          controller: _confirmPassController,
                          obscureText: _obscurePass,
                          style: const TextStyle(color: Colors.white, fontSize: 14),
                          decoration: _minimalInput(
                            'Nhập lại mật khẩu',
                            Icons.lock_reset_rounded,
                          ),
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'Tài khoản đăng ký đầu tiên tự động là Admin gia đình; các tài khoản sau là Thành viên.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Color(0xFF64748B),
                            fontSize: 11.5,
                          ),
                        ),
                      ],

                      if (_errorMsg != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          _errorMsg!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Color(0xFFF87171),
                            fontSize: 12.5,
                          ),
                        ),
                      ],

                      const SizedBox(height: 20),
                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: ElevatedButton(
                          onPressed: _isLoading ? null : _submit,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF2563EB),
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: _isLoading
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : Text(
                                  _isRegisterMode ? 'Tạo tài khoản' : 'Đăng nhập',
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _modeTab({
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: active ? const Color(0xFF2563EB) : Colors.transparent,
          borderRadius: BorderRadius.circular(11),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: active ? Colors.white : const Color(0xFF94A3B8),
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
