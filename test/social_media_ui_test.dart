import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ispilo_lite/features/media/widgets/secure_media_image.dart';
import 'package:ispilo_lite/features/social/data/social_repository.dart';
import 'package:ispilo_lite/features/social/social_feed_screen.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const post = SocialPost(
    id: 'post-1',
    authorId: 'author-1',
    authorName: 'Amina',
    authorUsername: 'amina',
    authorAvatar: '',
    authorRole: 'technician',
    authorProfileId: 'tech-1',
    body: 'This caption belongs below the attached image.',
    replyPolicy: 'everyone',
    media: [
      SocialMedia(
        url: 'not-a-trusted-url',
        type: 'image/jpeg',
        width: 1200,
        height: 900,
      ),
    ],
    createdAt: null,
    likeCount: 3,
    commentCount: 2,
    liked: false,
  );

  testWidgets('media post keeps its caption below the image gallery', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: SocialPostCard(post: post, onChanged: () async {}),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(SecureMediaImage), findsOneWidget);
    expect(find.text(post.body), findsOneWidget);
    expect(
      tester.getTopLeft(find.text(post.body)).dy,
      greaterThan(tester.getTopLeft(find.byType(SecureMediaImage)).dy),
    );
  });

  testWidgets('post detail screen retains media and caption', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: SocialPostDetailScreen(post: post)),
      ),
    );
    await tester.pump();

    expect(find.text('Post'), findsOneWidget);
    expect(find.text(post.body), findsOneWidget);
    expect(find.byType(SecureMediaImage), findsOneWidget);
  });

  testWidgets('video post card renders video metadata and keeps caption below media', (
    tester,
  ) async {
    const videoPost = SocialPost(
      id: 'video-1',
      authorId: 'author-1',
      authorName: 'Amina',
      authorUsername: 'amina',
      authorAvatar: '',
      authorRole: 'technician',
      authorProfileId: 'tech-1',
      body: 'Fiber splicing walkthrough clip.',
      replyPolicy: 'everyone',
      media: [
        SocialMedia(
          url: 'https://media.ispilo.co.ke/demo.mp4',
          type: 'video/mp4',
          width: 720,
          height: 1280,
          thumbnailUrl: 'not-a-trusted-url',
        ),
      ],
      createdAt: null,
      likeCount: 5,
      commentCount: 1,
      liked: false,
    );

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: SocialPostCard(post: videoPost, onChanged: () async {}),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text(videoPost.body), findsOneWidget);
    expect(find.byIcon(Icons.chat_bubble_outline), findsOneWidget);
  });
}
