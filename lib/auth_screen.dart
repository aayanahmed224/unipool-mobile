import 'package:flutter/material.dart';

import 'user_data.dart';
import 'home_dashboard.dart';
import 'services/auth_service.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  // Default front par Student Login rahega
  bool isDriverPortal = false;
  bool isLoginMode = true; // true = Login, false = Create Account

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _vehicleController = TextEditingController();

  bool _isLoading = false;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _vehicleController.dispose();
    super.dispose();
  }

  void _showMessage(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _handleSubmit() async {
    String email = _emailController.text.trim();
    String password = _passwordController.text.trim();
    String name = _nameController.text.trim();
    String vehicle = _vehicleController.text.trim();

    if (email.isEmpty || password.isEmpty || (!isLoginMode && name.isEmpty)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please fill all required fields!')),
      );
      return;
    }

    if (!isLoginMode && isDriverPortal && vehicle.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter your vehicle name (e.g. Honda CG 125)!'),
        ),
      );
      return;
    }

    setState(() => _isLoading = true);
    try {
      if (isLoginMode) {
        // Firebase Authentication se login
        final AppUser user = await AuthService.signIn(
          email: email,
          password: password,
        );

        // Validation: Student portal se Driver login na ho aur Driver portal se Student na ho
        if (isDriverPortal && !user.isDriver) {
          await AuthService.signOut();
          _showMessage(
            'This is a Student account! Please switch to Student Login.',
          );
          return;
        } else if (!isDriverPortal && user.isDriver) {
          await AuthService.signOut();
          _showMessage(
            'This is a Driver account! Please click Driver Login below.',
          );
          return;
        }

        _goToDashboard(user);
      } else {
        // Firebase par naya account (Student ya Driver ke hisaab se)
        final AppUser user = await AuthService.signUp(
          name: name,
          email: email,
          password: password,
          isDriver: isDriverPortal,
          vehicle: isDriverPortal ? vehicle : '',
        );

        if (!mounted) return;
        _showMessage(
          isCampusEmail(email)
              ? '${isDriverPortal ? "Driver" : "Student"} Account Created! '
                    'Verify your COMSATS email to get the Verified badge.'
              : '${isDriverPortal ? "Driver" : "Student"} Account Created!',
        );
        _goToDashboard(user);
      }
    } catch (e) {
      if (mounted) _showMessage(AuthService.friendlyError(e));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _goToDashboard(AppUser user) {
    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (context) => HomeDashboard(user: user)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: Icon(isDriverPortal ? Icons.two_wheeler : Icons.school),
        title: Text(
          isDriverPortal
              ? 'UniPool - Driver Portal'
              : 'UniPool - Student Portal',
        ),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Portal Icon
              Icon(
                isDriverPortal ? Icons.directions_car_filled : Icons.person_pin,
                size: 72,
                color: Colors.green[800],
              ),
              const SizedBox(height: 12),

              // TASK 02: Heading (Font 24, Bold)
              Text(
                isDriverPortal
                    ? (isLoginMode ? 'Driver Login' : 'Register as Driver')
                    : (isLoginMode ? 'Student Login' : 'Register as Student'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: Colors.green[900],
                ),
              ),
              const SizedBox(height: 6),

              // TASK 02: Paragraph (Font 16)
              Text(
                isDriverPortal
                    ? 'Login to offer rides and share fuel expenses with students.'
                    : 'Login to find and book affordable campus rides easily.',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 16, color: Colors.black54),
              ),
              const SizedBox(height: 28),

              // Main Login Box (Upper Section)
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: const [
                    BoxShadow(
                      color: Colors.black12,
                      blurRadius: 8,
                      offset: Offset(0, 3),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    if (!isLoginMode) ...[
                      TextField(
                        controller: _nameController,
                        decoration: const InputDecoration(
                          labelText: 'Full Name',
                          prefixIcon: Icon(Icons.person),
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],
                    TextField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(
                        labelText: 'Email Address',
                        prefixIcon: Icon(Icons.email),
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _passwordController,
                      obscureText: true,
                      decoration: const InputDecoration(
                        labelText: 'Password',
                        prefixIcon: Icon(Icons.lock),
                        border: OutlineInputBorder(),
                      ),
                    ),
                    // Agar Driver naya account bana raha hai toh Vehicle poochega
                    if (!isLoginMode && isDriverPortal) ...[
                      const SizedBox(height: 14),
                      TextField(
                        controller: _vehicleController,
                        decoration: const InputDecoration(
                          labelText: 'Vehicle (e.g., Honda CG 125, Cultus)',
                          prefixIcon: Icon(Icons.directions_bike),
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),

                    // Main Submit Button
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Theme.of(context).primaryColor,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: _isLoading ? null : _handleSubmit,
                        icon: _isLoading
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Icon(
                                isLoginMode ? Icons.login : Icons.person_add,
                                color: Colors.white,
                              ),
                        label: Text(
                          isLoginMode
                              ? (isDriverPortal
                                    ? 'Login as Driver'
                                    : 'Login as Student')
                              : (isDriverPortal
                                    ? 'Create Driver Account'
                                    : 'Create Student Account'),
                          style: const TextStyle(
                            fontSize: 16,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Toggle Login / Sign Up
                    TextButton(
                      onPressed: () {
                        setState(() {
                          isLoginMode = !isLoginMode;
                        });
                      },
                      child: Text(
                        isLoginMode
                            ? 'Don\'t have an account? Create New Account'
                            : 'Already registered? Back to Login',
                        style: TextStyle(
                          color: Colors.green[800],
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 24),

              // Lower Synced Section: Switch between Student & Driver Login
              Container(
                padding: const EdgeInsets.symmetric(
                  vertical: 14,
                  horizontal: 16,
                ),
                decoration: BoxDecoration(
                  color: Colors.green[50],
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.green.shade300),
                ),
                child: Column(
                  children: [
                    Text(
                      isDriverPortal
                          ? 'Looking to book a seat as a passenger?'
                          : 'Have a bike or car to offer rides?',
                      style: const TextStyle(
                        fontSize: 14,
                        color: Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          side: BorderSide(
                            color: Colors.green.shade800,
                            width: 1.5,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        onPressed: () {
                          setState(() {
                            isDriverPortal = !isDriverPortal;
                            isLoginMode = true;
                            _emailController.clear();
                            _passwordController.clear();
                          });
                        },
                        icon: Icon(
                          isDriverPortal ? Icons.school : Icons.drive_eta,
                          color: Colors.green[900],
                        ),
                        label: Text(
                          isDriverPortal
                              ? 'Switch to Student Login'
                              : 'Switch to Driver Login',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: Colors.green[900],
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
    );
  }
}
