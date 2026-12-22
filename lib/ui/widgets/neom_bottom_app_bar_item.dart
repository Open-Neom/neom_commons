import 'package:flutter/material.dart';

class NeomBottomAppBarItem {

  NeomBottomAppBarItem({
    required this.iconData,
    required this.text,
    this.animation,
    this.iconBuilder,
  });

  IconData iconData;
  String text;
  Widget? animation;
  Widget Function(Color color, double size)? iconBuilder;

}
