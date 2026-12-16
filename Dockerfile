FROM dart:3.6.0 AS build

# Create working directory
WORKDIR /tmp

# Copy app source code (except anything in .dockerignore) and AOT compile app.
COPY . .

# Resolve app dependencies.
RUN dart pub get

# Compile server. No --define here: the app never reads compile-time
# defines (no String.fromEnvironment); it reads `pathEtl` at runtime
# from the process environment (or a .env file), so the hosting
# platform must set `pathEtl` as a runtime environment variable.
RUN dart compile exe \
    bin/server.dart \
    -o bin/server

# Build minimal serving image from AOT-compiled `/server`
# and the pre-built AOT-runtime in the `/runtime/` directory of the base image.
FROM scratch
COPY --from=build /runtime/ /
COPY --from=build /tmp/bin/server /tmp/bin/

# Start server
CMD ["/tmp/bin/server"]
