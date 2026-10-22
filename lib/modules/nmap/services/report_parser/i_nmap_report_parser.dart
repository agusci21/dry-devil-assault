import 'package:dry_devil/modules/nmap/services/report_parser/input_output/parse_nmap_report_input.dart';
import 'package:dry_devil/modules/nmap/services/report_parser/input_output/parse_nmap_report_output.dart';

/// Parses the XML produced by `nmap -oX` into domain entities.
abstract interface class INmapReportParser {
  ParseNmapReportOutput parse(ParseNmapReportInput input);
}
