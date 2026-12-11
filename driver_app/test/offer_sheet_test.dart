import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:snakecare_driver/data/driver_repository.dart';
import 'package:snakecare_driver/domain/models.dart';
import 'package:snakecare_driver/features/offers/offer_sheet.dart';

class MockDriverRepository extends Mock implements DriverRepository {}

void main() {
  late MockDriverRepository repository;
  late int resolved;

  final offer = DispatchOffer(
    id: 'offer-1',
    tripId: 'trip-1',
    hospitalId: 'hospital-1',
    status: OfferStatus.pending,
    pickupLatitude: 18.52,
    pickupLongitude: 73.85,
    expiresAt: DateTime.now().add(const Duration(seconds: 45)),
    createdAt: DateTime.now(),
    secondsRemaining: 45,
    hospitalName: 'City Hospital',
    distanceKm: 3.4,
    eta: const EtaEstimate(
      distanceKm: 3.4,
      estimatedMinutes: 7,
      formula: 'straight_line_30kmh',
      disclaimer: 'rough estimate, not a routing result',
    ),
  );

  setUp(() {
    repository = MockDriverRepository();
    resolved = 0;
  });

  Widget subject() => MaterialApp(
        home: Scaffold(
          body: OfferSheet(
            offer: offer,
            repository: repository,
            onResolved: () => resolved++,
          ),
        ),
      );

  testWidgets('shows offer details and accepts successfully', (tester) async {
    when(() => repository.acceptOffer('offer-1')).thenAnswer((_) async =>
        Trip(
          id: 'trip-1',
          hospitalId: 'hospital-1',
          status: TripStatus.assigned,
          pickupLatitude: 18.52,
          pickupLongitude: 73.85,
        ));

    await tester.pumpWidget(subject());
    expect(find.text('Incoming trip offer'), findsOneWidget);
    expect(find.text('City Hospital'), findsOneWidget);
    expect(find.textContaining('3.4 km'), findsOneWidget);
    expect(find.textContaining('rough estimate'), findsOneWidget);

    await tester.tap(find.text('Accept'));
    await tester.pump();
    await tester.pump();

    verify(() => repository.acceptOffer('offer-1')).called(1);
    expect(resolved, 1);
  });

  testWidgets('refreshes after server reports an expired or taken offer', (tester) async {
    when(() => repository.acceptOffer('offer-1')).thenThrow(
      DioException(
        requestOptions: RequestOptions(path: '/offers/offer-1/accept'),
        response: Response(
          requestOptions: RequestOptions(path: '/offers/offer-1/accept'),
          statusCode: 410,
        ),
      ),
    );

    await tester.pumpWidget(subject());
    await tester.tap(find.text('Accept'));
    await tester.pump();
    await tester.pump();

    expect(find.textContaining('already taken or has expired'), findsOneWidget);
    expect(resolved, 1);
  });

  testWidgets('does not allow accepting an already expired offer', (tester) async {
    final expiredOffer = DispatchOffer(
      id: 'expired',
      tripId: 'trip-1',
      hospitalId: 'hospital-1',
      status: OfferStatus.pending,
      pickupLatitude: 18.5,
      pickupLongitude: 73.8,
      expiresAt: DateTime.now().add(const Duration(hours: 1)),
      createdAt: DateTime.now(),
      secondsRemaining: 0,
    );
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: OfferSheet(
          offer: expiredOffer,
          repository: repository,
          onResolved: () => resolved++,
        ),
      ),
    ));

    expect(find.text('Offer expired. Waiting for the server to refresh the offer list.'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byType(FilledButton).first).onPressed, isNull);
    verifyNever(() => repository.acceptOffer(any()));
  });


  testWidgets('uses server seconds remaining instead of the device clock', (tester) async {
    final serverActiveOffer = DispatchOffer(
      id: 'offer-server-active',
      tripId: 'trip-1',
      hospitalId: 'hospital-1',
      status: OfferStatus.pending,
      pickupLatitude: 18.5,
      pickupLongitude: 73.8,
      // Deliberately expired according to the device clock. The server says 45s remain.
      expiresAt: DateTime.now().subtract(const Duration(hours: 1)),
      createdAt: DateTime.now(),
      secondsRemaining: 45,
    );
    when(() => repository.acceptOffer('offer-server-active')).thenAnswer((_) async =>
        Trip(
          id: 'trip-1',
          hospitalId: 'hospital-1',
          status: TripStatus.assigned,
          pickupLatitude: 18.5,
          pickupLongitude: 73.8,
        ));

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: OfferSheet(
          offer: serverActiveOffer,
          repository: repository,
          onResolved: () => resolved++,
        ),
      ),
    ));

    expect(find.text('45 s'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byType(FilledButton).first).onPressed, isNotNull);
    await tester.tap(find.text('Accept'));
    await tester.pump();
    await tester.pump();
    verify(() => repository.acceptOffer('offer-server-active')).called(1);
  });

  testWidgets('disables accept when server expiry is missing', (tester) async {
    final unknownExpiryOffer = DispatchOffer(
      id: 'offer-no-server-expiry',
      tripId: 'trip-1',
      hospitalId: 'hospital-1',
      status: OfferStatus.pending,
      pickupLatitude: 18.5,
      pickupLongitude: 73.8,
      expiresAt: DateTime.now().add(const Duration(minutes: 5)),
      createdAt: DateTime.now(),
    );

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: OfferSheet(
          offer: unknownExpiryOffer,
          repository: repository,
          onResolved: () => resolved++,
        ),
      ),
    ));

    expect(find.textContaining('Waiting for the server to provide the offer expiry'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byType(FilledButton).first).onPressed, isNull);
    verifyNever(() => repository.acceptOffer(any()));
  });


  testWidgets('declines an offer through the repository', (tester) async {
    when(() => repository.declineOffer('offer-1')).thenAnswer((_) async =>
        DispatchOffer(
          id: 'offer-1',
          tripId: 'trip-1',
          hospitalId: 'hospital-1',
          status: OfferStatus.declined,
          pickupLatitude: 18.52,
          pickupLongitude: 73.85,
          expiresAt: DateTime.now(),
          createdAt: DateTime.now(),
          secondsRemaining: 45,
        ));

    await tester.pumpWidget(subject());
    await tester.tap(find.text('Decline'));
    await tester.pump();
    await tester.pump();

    verify(() => repository.declineOffer('offer-1')).called(1);
    expect(resolved, 1);
  });
}
