## Overview

This PR introduces a quantum-inspired email management system built on the Stacks blockchain using Clarity smart contracts. The implementation includes two core contracts that work together to analyze email urgency and schedule intelligent snoozing.

## What's New

### Contracts Implemented

**urgent-classifier** (292 lines)
- Email urgency analysis through emoji density calculation
- ALL CAPS detection for priority scoring  
- Weighted algorithmic scoring (0-100 scale)
- User classification history tracking
- Email metadata storage with hash-based privacy
- Five-tier urgency levels: critical, high, medium, low, minimal

**snooze-infinity-engine** (409 lines)
- Temporal scheduling with block-based timing
- Inconvenience maximization algorithms
- User behavior pattern analysis
- Infinite recurrence support
- Time-of-day weighting (morning, afternoon, evening, night)
- Snooze history tracking for behavioral insights

## Technical Highlights

### Data Structures
- Maps for email classifications, snooze schedules, and user patterns
- Principal-based access control
- Immutable blockchain history
- Privacy-preserving hash storage

### Key Functionality

**Classification System:**
- `classify-email`: Analyzes content and assigns urgency score
- `get-urgency-level`: Returns human-readable urgency classification
- `update-urgency-score`: Allows score adjustments by original classifier
- Emoji weight: 30%, Caps weight: 40%, Length weight: 30%

**Snoozing System:**
- `schedule-snooze`: Creates initial snooze with inconvenience timing
- `reschedule-snooze`: Updates existing snooze schedules
- `create-infinite-snooze`: Sets up recurring snooze patterns
- `should-reappear`: Checks if snoozed email is ready to resurface

### Algorithm Design

**Urgency Calculation:**
```
urgency_score = (emoji_density * 0.3) + (caps_percentage * 0.4) + (length_score * 0.3)
```

**Inconvenience Timing:**
- Adjusts snooze duration based on user tolerance patterns
- Applies time-block multipliers (morning: 150%, afternoon: 100%, evening: 120%, night: 80%)
- Maximizes relevance through behavioral learning

## Security & Privacy

- Email content never stored on-chain (hashes only)
- Principal-based authorization for updates
- Read-only public query functions
- Admin-only system controls

## Testing

All contracts pass `clarinet check` validation with zero errors. Warnings are related to standard untrusted input handling patterns.

## Configuration

**Clarinet.toml** updated with both contract definitions
**Package.json** configured for TypeScript testing

## Lines of Code

- urgent-classifier.clar: 292 lines
- snooze-infinity-engine.clar: 409 lines
- **Total: 701 lines of Clarity code**

## Next Steps

- Deploy to testnet for integration testing
- Implement frontend email client integration
- Add advanced pattern recognition features
- Build analytics dashboard for classification insights
