# 🎫 Event Ticketing with Anti-Scalping Logic

A decentralized event ticketing system built on Stacks blockchain that prevents scalping through innovative smart contract mechanisms.

## 🚀 Features

- **🎪 Event Creation**: Organizers can create events with customizable parameters
- **🎟️ NFT Tickets**: Each ticket is a unique non-fungible token
- **🛡️ Anti-Scalping Protection**: 
  - Maximum resale price caps
  - Transfer cooldown periods
  - Original buyer tracking
- **💰 Secure Payments**: Direct STX transfers to event creators
- **🔄 Resale Market**: Controlled secondary market for tickets
- **✅ Ticket Validation**: Use tickets at events with on-chain verification
- **🚫 Event Cancellation**: Organizers can cancel events with automatic refund system
- **🎯 Batch Purchasing**: Buy multiple tickets in a single transaction (up to 10)

## 🏗️ Contract Architecture

### Core Components

- **Events**: Store event details, pricing, and anti-scalping rules
- **Tickets**: NFTs with ownership tracking and usage status
- **Resale Listings**: Secondary market with price controls
- **User Tickets**: Track tickets owned by each user per event

### Anti-Scalping Mechanisms

1. **Price Ceiling**: Maximum resale price set by event creator
2. **Transfer Cooldown**: Minimum time between ticket transfers
3. **Original Owner Tracking**: Permanent record of first purchaser
4. **Usage Validation**: Tickets can only be used by current owner

## 📋 Usage Instructions

### For Event Organizers

#### Create an Event
```clarity
(contract-call? .event-ticketing-with-anti-scalping-logic create-event
  "Concert 2024"                    ;; event name
  "Amazing live music experience"   ;; description
  "Madison Square Garden"           ;; venue
  u1000000                         ;; event time (block height)
  u50000000                        ;; ticket price (micro-STX)
  u1000                            ;; max tickets
  u75000000                        ;; max resale price (micro-STX)
  u144                             ;; transfer cooldown (blocks ~24hrs)
)
```

#### Cancel Event (with Refunds)
```clarity
(contract-call? .event-ticketing-with-anti-scalping-logic cancel-event u1)
```

#### Deactivate Event (Admin)
```clarity
(contract-call? .event-ticketing-with-anti-scalping-logic deactivate-event u1)
```

### For Ticket Buyers

#### Purchase Primary Ticket
```clarity
(contract-call? .event-ticketing-with-anti-scalping-logic purchase-ticket u1)
```

#### Purchase Multiple Tickets (Batch)
```clarity
(contract-call? .event-ticketing-with-anti-scalping-logic purchase-tickets-batch 
  u1  ;; event ID
  u5  ;; quantity (1-10 tickets)
)
```

#### List Ticket for Resale
```clarity
(contract-call? .event-ticketing-with-anti-scalping-logic list-ticket-for-resale 
  u1          ;; ticket ID
  u60000000   ;; price (must be ≤ max resale price)
)
```

#### Purchase Resale Ticket
```clarity
(contract-call? .event-ticketing-with-anti-scalping-logic purchase-resale-ticket u1)
```

#### Use Ticket at Event
```clarity
(contract-call? .event-ticketing-with-anti-scalping-logic use-ticket u1)
```

#### Cancel Resale Listing
```clarity
(contract-call? .event-ticketing-with-anti-scalping-logic cancel-resale-listing u1)
```

#### Claim Refund (for Cancelled Events)
```clarity
(contract-call? .event-ticketing-with-anti-scalping-logic claim-refund 
  u1  ;; event ID
  u1  ;; ticket ID
)
```

### Query Functions

#### Get Event Details
```clarity
(contract-call? .event-ticketing-with-anti-scalping-logic get-event u1)
```

#### Get Ticket Information
```clarity
(contract-call? .event-ticketing-with-anti-scalping-logic get-ticket u1)
```

#### Check User's Tickets
```clarity
(contract-call? .event-ticketing-with-anti-scalping-logic get-user-tickets u1 'SP123...)
```

#### Check Transfer Eligibility
```clarity
(contract-call? .event-ticketing-with-anti-scalping-logic can-transfer-ticket u1)
```

#### Get Cooldown Remaining
```clarity
(contract-call? .event-ticketing-with-anti-scalping-logic get-ticket-transfer-cooldown-remaining u1)
```

#### Check if Event is Cancelled
```clarity
(contract-call? .event-ticketing-with-anti-scalping-logic is-event-cancelled u1)
```

#### Check Refund Eligibility
```clarity
(contract-call? .event-ticketing-with-anti-scalping-logic can-claim-refund u1 u1 'SP123...)
```

#### Get Refund Claim Details
```clarity
(contract-call? .event-ticketing-with-anti-scalping-logic get-refund-claim u1 u1)
```

#### Get Maximum Batch Size
```clarity
(contract-call? .event-ticketing-with-anti-scalping-logic get-max-batch-size)
```

#### Calculate Batch Purchase Cost
```clarity
(contract-call? .event-ticketing-with-anti-scalping-logic calculate-batch-cost u1 u5)
```

#### Check Batch Purchase Eligibility
```clarity
(contract-call? .event-ticketing-with-anti-scalping-logic can-purchase-batch u1 u5)
```

## 🔧 Development Setup

### Prerequisites
- [Clarinet](https://github.com/hirosystems/clarinet) installed
- Node.js and npm/pnpm for testing

### Installation
```bash
git clone <repository-url>
cd Event-Ticketing-with-Anti-Scalping-Logic
clarinet check
```

### Testing
```bash
clarinet test
```

### Deploy to Testnet
```bash
clarinet deploy --testnet
```

## 🎯 Core Anti-Scalping Logic

### Price Protection
- Event creators set maximum resale prices
- Listings above the cap are rejected
- Protects buyers from excessive markups

### Transfer Restrictions
- Configurable cooldown period between transfers
- Prevents rapid ticket flipping
- Allows genuine fans to buy and use tickets

### Ownership Tracking
- Original purchaser permanently recorded
- Transfer history maintained
- Enables potential loyalty programs

### Usage Validation
- Tickets marked as "used" after event attendance
- Prevents ticket reuse
- On-chain proof of attendance

## 🛡️ Security Features

- **Owner-only functions**: Event management restricted to creators
- **Transfer validation**: All transfers checked against anti-scalping rules
- **Price verification**: Automatic validation of resale price limits
- **Time-based controls**: Event timing and cooldown enforcement
- **Usage prevention**: Used tickets cannot be transferred
- **Cancellation protection**: Automatic refund system for cancelled events
- **Batch limits**: Configurable maximum batch size prevents abuse

## 📊 Data Structures

### Event
```clarity
{
  creator: principal,
  name: (string-ascii 64),
  description: (string-ascii 256),
  venue: (string-ascii 64),
  event-time: uint,
  ticket-price: uint,
  max-tickets: uint,
  tickets-sold: uint,
  max-resale-price: uint,
  transfer-cooldown: uint,
  is-active: bool,
  is-cancelled: bool,
  cancellation-time: (optional uint)
}
```

### Ticket
```clarity
{
  event-id: uint,
  owner: principal,
  original-owner: principal,
  purchase-time: uint,
  last-transfer-time: uint,
  purchase-price: uint,
  is-used: bool
}
```

## 🤝 Contributing

1. Fork the repository
2. Create a feature branch
3. Make your changes
4. Add tests
5. Submit a pull request

## 📄 License

MIT License - see LICENSE file for details

## 🎵 Built for the Community

This project demonstrates how blockchain technology can create fairer ticketing systems that benefit both event organizers and genuine fans while deterring scalping behavior.
