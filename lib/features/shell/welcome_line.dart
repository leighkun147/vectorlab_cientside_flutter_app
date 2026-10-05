/// Guest opens say "Welcome, Guest". A signed-in return says "Welcome back".
String welcomeGreeting({required String name, required bool returning}) {
  final who = name.trim().isEmpty ? 'Student' : name.trim();
  return returning ? 'Welcome back, $who' : 'Welcome, $who';
}
