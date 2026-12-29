# Reserved: Smithers GitHub Actions Runner

Not enabled and intentionally not part of the default stack. If reintroduced, first decide repository scope, registration credentials, whether jobs may access Docker, and whether a separate runner VM is warranted. Use an opt-in runner profile and a restricted environment; never copy old PATs or expose the Docker socket to untrusted jobs.
