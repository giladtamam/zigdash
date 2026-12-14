import 'package:flutter/material.dart';

import 'people_homes.dart' show PeopleHome;
import 'people_on_screen.dart';
import 'people_screen.dart';

/// Turning People on, then People itself: the steps, and at "That's
/// everyone" the People screen in their place, on the same route.
class PeopleFlow extends StatefulWidget {
  const PeopleFlow({super.key, required this.connectionId});

  final String connectionId;

  @override
  State<PeopleFlow> createState() => _PeopleFlowState();
}

class _PeopleFlowState extends State<PeopleFlow> {
  PeopleHome? _owned;

  @override
  Widget build(BuildContext context) {
    final owned = _owned;
    if (owned != null) {
      return PeopleScreen(home: owned.home, connectionId: widget.connectionId, name: owned.name);
    }
    return PeopleOnScreen(connectionId: widget.connectionId, onDone: (h) => setState(() => _owned = h));
  }
}
