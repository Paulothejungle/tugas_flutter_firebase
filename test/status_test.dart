import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_firebase/models/status.dart';

void main() {
  group('StatusFeed & StatusItem', () {
    test('fromJson membaca status teks dan foto', () {
      final feed = StatusFeed.fromJson({
        'my_statuses': [
          {
            'id': 1,
            'user_id': 6,
            'type': 'text',
            'text': 'Semangat kuliah!',
            'background_color': '#6A1B9A',
            'image_path': null,
            'created_at': '2027-01-02T10:00:00',
            'expires_at': '2027-01-03T10:00:00',
            'is_mine': true,
            'is_viewed': true,
            'view_count': 3,
          },
        ],
        'other_statuses': [
          {
            'user': {
              'id': 2,
              'name': 'Sari Dewi',
              'email': 'sari@kampus.ac.id',
              'photo_url': null,
            },
            'items': [
              {
                'id': 2,
                'user_id': 2,
                'type': 'image',
                'text': 'Lagi ngopi',
                'background_color': '#000000',
                'image_path': '/static/uploads/statuses/abc.jpg',
                'created_at': '2027-01-02T11:00:00',
                'expires_at': '2027-01-03T11:00:00',
                'is_mine': false,
                'is_viewed': false,
                'view_count': 0,
              },
            ],
            'has_unviewed': true,
            'latest_at': '2027-01-02T11:00:00',
          },
        ],
      });

      expect(feed.myStatuses.length, 1);
      expect(feed.myStatuses.first.parsedColor, const Color(0xFF6A1B9A));
      expect(feed.myStatuses.first.viewCount, 3);

      expect(feed.otherStatuses.length, 1);
      final group = feed.otherStatuses.first;
      expect(group.user.displayName, 'Sari Dewi');
      expect(group.hasUnviewed, isTrue);
      expect(group.items.first.isImage, isTrue);
      expect(
        group.items.first.resolvedImageUrl,
        endsWith('/static/uploads/statuses/abc.jpg'),
      );
    });

    test('StatusViewer.fromJson membaca data penonton', () {
      final viewer = StatusViewer.fromJson({
        'id': 5,
        'name': 'Budi',
        'email': 'budi@kampus.ac.id',
        'photo_url': null,
        'viewed_at': '2027-01-02T12:00:00',
      });
      expect(viewer.displayName, 'Budi');
      expect(viewer.viewedAt, DateTime(2027, 1, 2, 12, 0));
    });
  });
}
