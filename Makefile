dev-web:
	cd aviary_web &&\
	flutter pub get &&\
	flutter run -d chrome

dev-api:
	cd aviary_server &&	dart run build_runner watch

build:
	cd aviary_web &&\
	flutter pub get &&\
	flutter build web
	dart format **/*.dart
