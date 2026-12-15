//**************************************************************************
// Top-level route enumeration and metadata for the four LogScore Web     *
// presentation pages (Domov, Sistem skupaj, SK-Evidenca, ZGS-Sodnik).     *
//**************************************************************************

import 'package:flutter/material.dart';

// Identifies the four dedicated pages of the LogScore presentation site.
enum LogScorePage {
  welcome('Domov', Icons.home_outlined),
  ecosystem('Sistem skupaj', Icons.hub_outlined),
  skEvidenca('SK-Evidenca', Icons.desktop_windows_outlined),
  zgsSodnik('ZGS-Sodnik', Icons.smartphone_outlined);

  final String navTitle;
  final IconData navIcon;

  const LogScorePage(this.navTitle, this.navIcon);
}
