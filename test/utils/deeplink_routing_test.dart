import 'package:flutter_test/flutter_test.dart';
import 'package:neom_commons/utils/deeplink_utilities.dart';
import 'package:neom_core/utils/constants/app_route_constants.dart';

void main() {
  group('DeeplinkUtilities Routing & Slug Generation Tests', () {
    test('generateVanityUrl should format profile slugs with "@" prefix correctly', () {
      // 1. Profile slug that doesn't start with @
      final url1 = DeeplinkUtilities.generateVanityUrl(type: 'profile', slug: 'serzenmontoya');
      expect(url1, contains('/@serzenmontoya'));

      // 2. Profile slug that already starts with @
      final url2 = DeeplinkUtilities.generateVanityUrl(type: 'profile', slug: '@emmanuel');
      expect(url2, contains('/@emmanuel'));

      // 3. Fallback to ID if slug is empty
      final url3 = DeeplinkUtilities.generateVanityUrl(type: 'profile', id: '123456');
      expect(url3, contains('/@123456'));
    });

    test('generateVanityUrl should format posts with "/p/" prefix correctly', () {
      final url = DeeplinkUtilities.generateVanityUrl(type: 'post', id: 'xyz987');
      expect(url, contains('/p/xyz987'));
    });

    test('generateVanityUrl should format collectives with "/collective/" prefix correctly', () {
      // 1. Collective with slug
      final url1 = DeeplinkUtilities.generateVanityUrl(type: 'collective', slug: 'daft-punk');
      expect(url1, contains('/daft-punk'));

      // 2. Collective fallback to ID
      final url2 = DeeplinkUtilities.generateVanityUrl(type: 'collective', id: 'col123');
      expect(url2, contains('/collective/col123'));
    });

    test('Restful Path Builders should build correct routes', () {
      expect(AppRouteConstants.postPath('p123'), equals('/post/p123'));
      expect(AppRouteConstants.postPath('p123', slug: 'first-release'), equals('/post/first-release'));
      expect(AppRouteConstants.matePath('m123'), equals('/mate/m123'));
      expect(AppRouteConstants.matePath('m123', slug: 'serzen'), equals('/mate/serzen'));
      expect(AppRouteConstants.collectivePath('c123'), equals('/collective/c123'));
    });

    test('resolveDirectRoute resolves 1-tap Neom Watch ecosystem deep links accurately', () {
      expect(
        DeeplinkUtilities.resolveDirectRoute(
          Uri.parse('emxi:///reading/el-libro-rojo?page=42'),
        ),
        equals('/reading/el-libro-rojo?page=42'),
      );
      expect(
        DeeplinkUtilities.resolveDirectRoute(
          Uri.parse('emxi://reading/book123?page=7'),
        ),
        equals('/reading/book123?page=7'),
      );
      expect(
        DeeplinkUtilities.resolveDirectRoute(
          Uri.parse('emxi://books/book123/page/19'),
        ),
        equals('/reading/book123?page=19'),
      );
      expect(
        DeeplinkUtilities.resolveDirectRoute(Uri.parse('emxi:///nupale/home')),
        equals(AppRouteConstants.nupaleHome),
      );
      expect(
        DeeplinkUtilities.resolveDirectRoute(Uri.parse('gigmeout:///live')),
        equals(AppRouteConstants.liveDiscover),
      );
      expect(
        DeeplinkUtilities.resolveDirectRoute(Uri.parse('gigmeout:///casete/home')),
        equals(AppRouteConstants.caseteHome),
      );
      expect(
        DeeplinkUtilities.resolveDirectRoute(Uri.parse('gigmeout:///daw')),
        equals(AppRouteConstants.dawProjects),
      );
      for (final view in ['editor', 'mixer']) {
        final resolved = DeeplinkUtilities.resolveDirectRoute(
          Uri.parse(
            'gigmeout:///daw/$view?projectId=demo%2B1&source=local'
            '&localCopy=true&unexpected=ignored',
          ),
        );
        final route = Uri.parse(resolved!);
        expect(
          route.path,
          view == 'editor' ? AppRouteConstants.dawEditor : AppRouteConstants.dawMixer,
        );
        expect(route.queryParameters, {
          'projectId': 'demo+1',
          'source': 'local',
          'localCopy': 'true',
        });
      }
      expect(
        DeeplinkUtilities.resolveDirectRoute(Uri.parse('cyberneom:///chamber')),
        equals(AppRouteConstants.chamber),
      );
      expect(
        DeeplinkUtilities.resolveDirectRoute(
          Uri.parse('cyberneom:///chamber/neuro'),
        ),
        equals(AppRouteConstants.chamberNeuro),
      );
      expect(
        DeeplinkUtilities.resolveDirectRoute(
          Uri.parse('cyberneom:///generator?hz=432'),
        ),
        equals('/generator?hz=432'),
      );
      expect(
        DeeplinkUtilities.resolveDirectRoute(
          Uri.parse('javascript:alert(1)'),
        ),
        isNull,
      );
    });
  });
}
