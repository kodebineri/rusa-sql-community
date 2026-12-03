import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// SVG icon catalog for Rusa.
/// Strictly adheres to UI Constraint #5: "do not use generic Icon widget, use svg icon as much as possible".
class CompassSvg extends StatelessWidget {
  final String svgString;
  final double size;
  final Color? color;

  const CompassSvg({
    super.key,
    required this.svgString,
    this.size = 14.0,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return SvgPicture.string(
      svgString,
      width: size,
      height: size,
      colorFilter:
          color != null ? ColorFilter.mode(color!, BlendMode.srcIn) : null,
    );
  }
}

class CompassSvgIcons {
  // Rusa brand mark — a simple deer head (placeholder; swap for the final
  // logo). Stroke-based so it can be tinted with `CompassSvg(color: ...)`.
  static const String rusa = '''
  <svg width="100%" height="100%" viewBox="0 0 836 482" version="1.1" xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" xml:space="preserve" xmlns:affinity="https://www.affinity.studio/" style="fill-rule:evenodd;clip-rule:evenodd;stroke-linejoin:round;stroke-miterlimit:2;">
      <g transform="matrix(1,0,0,1,-9244.36883,-1501.438063)">
          <g transform="matrix(0.341333,0,0,0.512,6026.8,1230.003968)">
              <path d="M11333.159,802.754C11297.466,713.468 11220.997,638.167 11114.404,594.99C11091.503,585.713 11082.776,566.418 11094.169,550.248C11105.562,534.078 11133.409,526.236 11158.741,532.063C11352.151,576.555 11494.257,678.214 11561.354,802.754L11333.159,802.754ZM11873.362,844.99C11873.412,845.405 11873.451,845.823 11873.478,846.242C11874.591,863.196 11857.282,878.234 11832.43,881.905C11751.088,893.919 11666.176,934.154 11603.606,992.755C11600.801,1032.377 11590.939,1072.533 11573.466,1112.422L11103.351,1112.422C11095.168,1034.984 11032.862,959.049 10943.738,906.883C10923.894,895.268 10920.1,875.628 10934.883,861.04C10949.665,846.452 10978.412,841.468 11001.983,849.406C11153.19,900.328 11266.819,982.188 11319.732,1070.798C11356.853,994.401 11364.251,916.408 11346.724,844.99L11873.362,844.99ZM11552.015,1154.658C11521.117,1207.958 11478.379,1255.807 11426.839,1297.164L10993.825,1297.164C11034.886,1271.345 11067.186,1239.927 11085.978,1203.619C11094.29,1187.56 11099.637,1171.167 11102.285,1154.658L11552.015,1154.658ZM11367.669,1339.4C11185.558,1455.087 10926.167,1501.904 10685.96,1446.83C10681.859,1445.927 10678.007,1444.704 10674.458,1443.21C10667.99,1440.492 10662.594,1436.899 10658.531,1432.745C10654.786,1428.922 10652.15,1424.601 10650.876,1420.003C10649.834,1416.261 10649.7,1412.361 10650.589,1408.442C10651.38,1404.914 10652.957,1401.562 10655.196,1398.466C10658.492,1393.896 10663.198,1389.933 10668.881,1386.779C10674.155,1383.847 10680.306,1381.595 10687.034,1380.217C10691.266,1379.348 10695.699,1378.83 10700.245,1378.705C10771.692,1375.962 10843.426,1362.399 10906.203,1339.4L11367.669,1339.4Z" style="fill:white;fill-opacity:0.76;"/>
          </g>
          <g transform="matrix(0.341333,0,0,0.512,6026.8,1230.003968)">
              <path d="M9966.841,802.754L9738.646,802.754C9805.743,678.214 9947.849,576.555 10141.259,532.063C10166.591,526.236 10194.438,534.078 10205.831,550.248C10217.224,566.418 10208.497,585.713 10185.596,594.99C10079.003,638.167 10002.534,713.468 9966.841,802.754ZM10196.649,1112.422L9726.534,1112.422C9709.061,1072.533 9699.199,1032.377 9696.394,992.755C9633.824,934.154 9548.912,893.919 9467.57,881.905C9442.718,878.234 9425.409,863.196 9426.522,846.242C9426.549,845.823 9426.588,845.405 9426.638,844.99L9953.276,844.99C9935.749,916.408 9943.147,994.401 9980.268,1070.798C10033.181,982.188 10146.81,900.328 10298.017,849.406C10321.588,841.468 10350.335,846.452 10365.117,861.04C10379.9,875.628 10376.106,895.268 10356.262,906.883C10267.138,959.049 10204.832,1034.984 10196.649,1112.422ZM10306.175,1297.164L9873.161,1297.164C9821.621,1255.807 9778.883,1207.958 9747.985,1154.658L10197.715,1154.658C10200.363,1171.167 10205.71,1187.56 10214.022,1203.619C10232.814,1239.927 10265.114,1271.345 10306.175,1297.164ZM9932.331,1339.4L10393.797,1339.4C10456.574,1362.399 10528.308,1375.962 10599.755,1378.705C10604.301,1378.83 10608.734,1379.348 10612.966,1380.217C10619.694,1381.595 10625.845,1383.847 10631.119,1386.779C10636.802,1389.933 10641.508,1393.896 10644.804,1398.466C10647.043,1401.562 10648.62,1404.914 10649.411,1408.442C10650.3,1412.361 10650.166,1416.261 10649.124,1420.003C10647.85,1424.601 10645.214,1428.922 10641.469,1432.745C10637.406,1436.899 10632.01,1440.492 10625.542,1443.21C10621.993,1444.704 10618.141,1445.927 10614.04,1446.83C10373.833,1501.904 10114.442,1455.087 9932.331,1339.4Z" style="fill:white;fill-opacity:0.76;"/>
          </g>
      </g>
  </svg>
''';

  // Terminal / SQL prompt icon
  static const String terminal =
      '''<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg">
  <polyline points="4 17 10 11 4 5"></polyline>
  <line x1="12" y1="19" x2="20" y2="19"></line>
</svg>
''';

  // Search / Query icon
  static const String search = '''
<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg">
  <circle cx="11" cy="11" r="8"></circle>
  <line x1="21" y1="21" x2="16.65" y2="16.65"></line>
</svg>
''';

  // SlidersHorizontal / Options icon
  static const String sliders = '''
<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg">
  <line x1="21" y1="4" x2="14" y2="4"></line>
  <line x1="10" y1="4" x2="3" y2="4"></line>
  <line x1="21" y1="12" x2="12" y2="12"></line>
  <line x1="8" y1="12" x2="3" y2="12"></line>
  <line x1="21" y1="20" x2="16" y2="20"></line>
  <line x1="12" y1="20" x2="3" y2="20"></line>
  <line x1="14" y1="2" x2="14" y2="6"></line>
  <line x1="8" y1="10" x2="8" y2="14"></line>
  <line x1="16" y1="18" x2="16" y2="22"></line>
</svg>
''';

  // RotateCcw / Reset icon
  static const String rotateCcw = '''
<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg">
  <polyline points="1 4 1 10 7 10"></polyline>
  <path d="M3.51 15a9 9 0 1 0 2.13-9.36L1 10"></path>
</svg>
''';

  // Database icon
  static const String database = '''
<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg">
  <ellipse cx="12" cy="5" rx="9" ry="3"></ellipse>
  <path d="M21 12c0 1.66-4 3-9 3s-9-1.34-9-3"></path>
  <path d="M3 5v14c0 1.66 4 3 9 3s9-1.34 9-3V5"></path>
</svg>
''';

  // Table2 / Collection icon
  static const String table = '''
<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg">
  <rect x="3" y="3" width="18" height="18" rx="2"></rect>
  <path d="M3 9h18"></path>
  <path d="M3 15h18"></path>
  <path d="M9 3v18"></path>
  <path d="M15 3v18"></path>
</svg>
''';

  // Code2 / JSON / Language Export icon
  static const String code = '''
<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg">
  <polyline points="16 18 22 12 16 6"></polyline>
  <polyline points="8 6 2 12 8 18"></polyline>
</svg>
''';

  // Braces / JSON export icon
  static const String json = '''
<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg">
  <path d="M8 3H7a2 2 0 0 0-2 2v5a2 2 0 0 1-2 2 2 2 0 0 1 2 2v5a2 2 0 0 0 2 2h1"></path>
  <path d="M16 21h1a2 2 0 0 0 2-2v-5a2 2 0 0 1 2-2 2 2 0 0 1-2-2V5a2 2 0 0 0-2-2h-1"></path>
</svg>
''';

  // Spreadsheet / CSV export icon
  static const String csv = '''
<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg">
  <rect x="3" y="3" width="18" height="18" rx="2"></rect>
  <path d="M3 9h18"></path>
  <path d="M3 15h18"></path>
  <path d="M9 3v18"></path>
  <path d="M15 3v18"></path>
</svg>
''';

  // Database / SQL export icon
  static const String sql = '''
<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg">
  <ellipse cx="12" cy="5" rx="9" ry="3"></ellipse>
  <path d="M21 12c0 1.66-4 3-9 3s-9-1.34-9-3"></path>
  <path d="M3 5v14c0 1.66 4 3 9 3s9-1.34 9-3V5"></path>
</svg>
''';

  // Tree / Layers icon
  static const String layers = '''
<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg">
  <polygon points="12 2 2 7 12 12 22 7 12 2"></polygon>
  <polyline points="2 17 12 22 22 17"></polyline>
  <polyline points="2 12 12 17 22 12"></polyline>
</svg>
''';

  // BarChart2 / Schema icon
  static const String barChart = '''
<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg">
  <line x1="18" y1="20" x2="18" y2="10"></line>
  <line x1="12" y1="20" x2="12" y2="4"></line>
  <line x1="6" y1="20" x2="6" y2="14"></line>
</svg>
''';

  // Key / Index icon
  static const String key = '''
<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg">
  <circle cx="7.5" cy="15.5" r="5.5"></circle>
  <path d="m21 2-9.6 9.6"></path>
  <path d="m15.5 7.5 3 3L22 7l-3-3"></path>
</svg>
''';

  // Shield / Validation icon
  static const String shieldCheck = '''
<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg">
  <path d="M12 22s8-4 8-10V5l-8-3-8 3v7c0 6 8 10 8 10z"></path>
  <polyline points="9 12 11 14 15 10"></polyline>
</svg>
''';

  // Activity / Explain Plan icon
  static const String activity = '''
<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg">
  <polyline points="22 12 18 12 15 21 9 3 6 12 2 12"></polyline>
</svg>
''';

  // Plus icon
  static const String plus = '''
<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg">
  <line x1="12" y1="5" x2="12" y2="19"></line>
  <line x1="5" y1="12" x2="19" y2="12"></line>
</svg>
''';

  // Trash2 / Delete icon
  static const String trash = '''
<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg">
  <polyline points="3 6 5 6 21 6"></polyline>
  <path d="M19 6v14a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V6m3 0V4a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2"></path>
  <line x1="10" y1="11" x2="10" y2="17"></line>
  <line x1="14" y1="11" x2="14" y2="17"></line>
</svg>
''';

  // Copy icon
  static const String copy = '''
<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg">
  <rect x="9" y="9" width="13" height="13" rx="2" ry="2"></rect>
  <path d="M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1"></path>
</svg>
''';

  // File / Document icon
  static const String file = '''
<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg">
  <path d="M14 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V8z"></path>
  <polyline points="14 2 14 8 20 8"></polyline>
</svg>
''';

  // Upload icon
  static const String upload = '''
<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg">
  <path d="M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4"></path>
  <polyline points="17 8 12 3 7 8"></polyline>
  <line x1="12" y1="3" x2="12" y2="15"></line>
</svg>
''';

  // Download icon (mirror of upload)
  static const String download = '''
<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg">
  <path d="M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4"></path>
  <polyline points="7 10 12 15 17 10"></polyline>
  <line x1="12" y1="15" x2="12" y2="3"></line>
</svg>
''';

  // Check / Success icon
  static const String check = '''
<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg">
  <polyline points="20 6 9 17 4 12"></polyline>
</svg>
''';

  // Edit / Pencil icon
  static const String pencil = '''
<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg">
  <path d="M17 3a2.828 2.828 0 1 1 4 4L7.5 20.5 2 22l1.5-5.5L17 3z"></path>
</svg>
''';

  // Eye / View icon
  static const String eye = '''
<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg">
  <path d="M1 12s4-8 11-8 11 8 11 8-4 8-11 8-11-8-11-8z"></path>
  <circle cx="12" cy="12" r="3"></circle>
</svg>
''';

  // Chevron Down
  static const String chevronDown = '''
<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg">
  <polyline points="6 9 12 15 18 9"></polyline>
</svg>
''';

  // Chevron Left
  static const String chevronLeft = '''
<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg">
  <polyline points="15 18 9 12 15 6"></polyline>
</svg>
''';

  // Chevron Right
  static const String chevronRight = '''
<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg">
  <polyline points="9 18 15 12 9 6"></polyline>
</svg>
''';

  // Chevron Up
  static const String chevronUp = '''
<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg">
  <polyline points="18 15 12 9 6 15"></polyline>
</svg>
''';

  // Close / X icon
  static const String close = '''
<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg">
  <line x1="18" y1="6" x2="6" y2="18"></line>
  <line x1="6" y1="6" x2="18" y2="18"></line>
</svg>
''';

  // Play / Execute icon
  static const String play = '''
<svg viewBox="0 0 24 24" fill="currentColor" stroke="none" xmlns="http://www.w3.org/2000/svg">
  <polygon points="5 3 19 12 5 21 5 3"></polygon>
</svg>
''';

  // Menu / Hamburger icon
  static const String menu = '''
<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg">
  <line x1="3" y1="12" x2="21" y2="12"></line>
  <line x1="3" y1="6" x2="21" y2="6"></line>
  <line x1="3" y1="18" x2="21" y2="18"></line>
</svg>
''';

  // Sun / Light theme icon
  static const String sun = '''
<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg">
  <circle cx="12" cy="12" r="5"></circle>
  <line x1="12" y1="1" x2="12" y2="3"></line>
  <line x1="12" y1="21" x2="12" y2="23"></line>
  <line x1="4.22" y1="4.22" x2="5.64" y2="5.64"></line>
  <line x1="18.36" y1="18.36" x2="19.78" y2="19.78"></line>
  <line x1="1" y1="12" x2="3" y2="12"></line>
  <line x1="21" y1="12" x2="23" y2="12"></line>
  <line x1="4.22" y1="19.78" x2="5.64" y2="18.36"></line>
  <line x1="18.36" y1="5.64" x2="19.78" y2="4.22"></line>
</svg>
''';

  // Moon / Dark theme icon
  static const String moon = '''
<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg">
  <path d="M21 12.79A9 9 0 1 1 11.21 3 7 7 0 0 0 21 12.79z"></path>
</svg>
''';

  // Zap icon
  static const String zap = '''
<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg">
  <polygon points="13 2 3 14 12 14 11 22 21 10 12 10 13 2"></polygon>
</svg>
''';

  // ArrowUpDown / Sort icon
  static const String arrowUpDown = '''
<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg">
  <path d="m21 16-4 4-4-4"></path>
  <path d="M17 20V4"></path>
  <path d="m3 8 4-4 4 4"></path>
  <path d="M7 4v16"></path>
</svg>
''';

  // MoreVertical / overflow menu icon
  static const String moreVertical = '''
<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg">
  <circle cx="12" cy="12" r="1"></circle>
  <circle cx="12" cy="5" r="1"></circle>
  <circle cx="12" cy="19" r="1"></circle>
</svg>
''';

  // Cut / scissors icon (text context menu)
  static const String cut = '''
<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg">
  <circle cx="6" cy="6" r="3"></circle>
  <circle cx="6" cy="18" r="3"></circle>
  <line x1="20" y1="4" x2="8.12" y2="15.88"></line>
  <line x1="14.47" y1="14.48" x2="20" y2="20"></line>
  <line x1="8.12" y1="8.12" x2="12" y2="12"></line>
</svg>
''';

  // Paste / clipboard icon (text context menu)
  static const String paste = '''
<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg">
  <path d="M16 4h2a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2h2"></path>
  <rect x="8" y="2" width="8" height="4" rx="1" ry="1"></rect>
</svg>
''';

  // Select all / dashed box icon (text context menu)
  static const String selectAll = '''
<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" stroke-dasharray="4 3" xmlns="http://www.w3.org/2000/svg">
  <rect x="3" y="3" width="18" height="18" rx="2" ry="2"></rect>
</svg>
''';
}
