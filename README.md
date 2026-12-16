# Forgotten Land App crons

Schedules the ETL jobs (online players, exp record, exp gain, events,
rookmaster) by calling the ETL service over HTTP.

## Configuration

`pathEtl` (base URL of the ETL service) is read at runtime from the
process environment, falling back to a local `.env` file. Set it as a
runtime environment variable on the hosting platform. It is not a
Docker build argument: the image build does not need it, and passing
`--build-arg pathEtl=...` has no effect.
