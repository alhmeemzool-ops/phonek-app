# PhoneK Spec Kit workspace

This folder contains the PhoneK project constitution, reusable spec/plan/task templates and the OTP security feature artifacts. It is tracked in Git so every engineering change can be reviewed alongside its acceptance criteria.

## Official GitHub Spec Kit CLI

Install the official CLI on a developer workstation:

    uv tool install specify-cli

Then inspect the CLI and the existing-project instructions before initializing any agent-specific files:

    specify --help

Official project and existing-project instructions:
https://github.com/github/spec-kit
https://github.github.io/spec-kit/how-to/existing-projects.html

Do not run an initialization command that overwrites the existing .specify workspace. Review its diff first and preserve the PhoneK constitution and existing feature artifacts.

## PhoneK workflow

For each substantial feature or security fix:
1. Create a feature folder under specs/ with a specification.
2. Record repository facts and a plan before changing code.
3. Break implementation into reviewable tasks.
4. Add positive, negative, cross-account, replay and concurrency tests as appropriate.
5. Update task status only after the relevant command or live check has actually passed.
6. Record deployment prerequisites and rollback steps.

Current feature: specs/otp-security/
