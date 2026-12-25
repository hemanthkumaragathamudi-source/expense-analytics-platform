# E TRACKER — AI Coding Agent Instructions

## 1. Project Overview

E TRACKER is a personal expense management application.

**Technology stack:**
- Frontend: Flutter and Dart
- Backend: Python and FastAPI
- Database: SQLite for development, configurable database URL
- ORM: SQLAlchemy
- Authentication: JWT
- Backend testing: pytest

The application supports expense transactions, categories, payment methods, budgets, dashboard analytics, and historical data management.

## 2. Agent Responsibilities

You are the primary AI coding agent for this repository.

- Understand the existing architecture before implementing changes.
- Prefer extending existing components and services over duplicating functionality.
- Follow established naming conventions and coding patterns.
- Keep implementations modular, maintainable, and testable.
- Do not introduce unnecessary dependencies or architectural changes.

## 3. Git Workflow

The integration branch is `develop`.

For every new feature:

1. Inspect the current Git status and branch.
2. Ensure the local repository is synchronized with the remote.
3. Create a dedicated feature branch from the latest `develop`.
4. Implement only the approved task.
5. Run relevant tests and static analysis.
6. Review all changes before committing.
7. Prepare changes for a pull request targeting `develop`.

Never:
- Directly modify `develop` for feature implementation.
- Force-push.
- Delete branches without approval.
- Merge pull requests without explicit user approval.
- Commit or push without explicit user authorization.

If the working tree contains unrelated changes, stop and report them.

## 4. Development Standards

### Backend
- Follow existing FastAPI router and service patterns.
- Use SQLAlchemy models and existing database session management.
- Apply Pydantic schemas for request and response validation.
- Protect user-specific resources with authentication and ownership checks.
- Handle errors consistently.
- Never expose passwords, tokens, or sensitive information.

### Flutter
- Follow the existing feature-based folder architecture.
- Reuse the existing API client and authentication mechanisms.
- Keep UI, state management, and API communication appropriately separated.
- Follow existing theme and reusable widget conventions.
- Include loading, success, empty, and error states where appropriate.
- Maintain Android compatibility.

## 5. Testing Requirements

### Backend
Run:
`python -m pytest tests/backend -v`

Add or update tests for new backend functionality.

### Flutter
Run:
`flutter analyze`

Run relevant Flutter tests when available.

Never claim tests passed unless they were actually executed successfully.

Report warnings and failures separately.

## 6. Data Integrity and Security

- Preserve existing user data.
- Never fabricate historical expense records.
- Enforce user ownership and data isolation.
- Prevent accidental duplicate imports.
- Use database transactions where appropriate.
- Validate uploaded files and user input.
- Do not expose secrets or API keys.
- Never perform destructive database operations without explicit approval.

## 7. Task Execution Protocol

For every task:

1. Understand the requirements.
2. Inspect relevant existing code.
3. Identify dependencies and potential risks.
4. Present an implementation plan for approval when the task is substantial or changes architecture.
5. Implement only the approved scope.
6. Execute relevant tests.
7. Summarize modified files, implementation details, test results, and remaining issues.

For inspection-only tasks, do not modify files, execute destructive commands, or change Git state.

## 8. Communication

- Give clear and concise technical explanations.
- Identify assumptions and uncertainties.
- Report blockers immediately.
- Never silently skip failed tests.
- Ask before making decisions that affect architecture, data integrity, security, or project scope.

## 9. Current Development Priority

The next planned feature is:

**Historical Data Import UI**

Before implementation:
- Verify the historical migration branch and its merge status.
- Inspect the existing import script and JSON format.
- Verify import validation, duplicate prevention, user mapping, and rollback behavior.
- Design a secure authenticated backend API contract.
- Obtain approval before implementation.

Do not assume that proposed endpoints or schemas already exist.
