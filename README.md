# MedLink - Remote Doctor Consult Payments 👩‍⚕️

## Overview

MedLink is a decentralized telemedicine payment platform built on the Stacks blockchain that facilitates secure, transparent payments for remote medical consultations. The system connects patients with licensed healthcare providers while ensuring fair compensation and quality service delivery.

## Core Features

### 🏥 Doctor Management
- **Doctor Registration**: Licensed physicians can register on the platform
- **Specialization Tracking**: Support for various medical specialties
- **Availability Management**: Doctors set their consultation schedules
- **Rate Setting**: Flexible pricing for different consultation types

### 👨‍⚕️ Consultation System
- **Appointment Booking**: Patients can schedule consultations
- **Escrow Payments**: Secure payment holding until consultation completion
- **Session Management**: Track consultation status and duration
- **Quality Assurance**: Rating system for both patients and doctors

## Smart Contracts

### 1. Doctor Registry (`doctor-registry.clar`)
- Manages doctor registration and verification
- Handles specialization and licensing information
- Controls availability and consultation rates
- Tracks doctor performance metrics

### 2. Consultation Manager (`consultation-manager.clar`)
- Handles consultation booking and scheduling
- Manages escrow payment system
- Tracks consultation status and completion
- Processes payments and ratings

## Key Functions

- `register-doctor`: Register as a healthcare provider
- `book-consultation`: Schedule a consultation appointment
- `start-consultation`: Begin a medical consultation
- `complete-consultation`: Mark consultation as finished
- `process-payment`: Release escrowed funds to doctor
- `rate-consultation`: Provide feedback on consultation quality

## Getting Started

### Prerequisites
- [Clarinet](https://github.com/hirosystems/clarinet) installed
- Basic understanding of Clarity smart contracts
- Stacks wallet for interaction

### Installation
```bash
git clone <repository-url>
cd medlink
clarinet check
clarinet test
```

## Usage Examples

### Register as a Doctor
```clarity
(contract-call? .doctor-registry register-doctor 
  "Dr. Sarah Johnson"
  "Cardiology"
  "MD-12345"
  u50000000) ;; 500 STX consultation fee
```

### Book a Consultation
```clarity
(contract-call? .consultation-manager book-consultation 
  'ST1DOCTOR123...  ;; doctor's address
  u1609459200      ;; appointment timestamp
  u50000000)       ;; payment amount
```

## License

This project is licensed under the MIT License.

## Disclaimer

This is experimental software. Always verify doctor credentials and platform security before using for actual medical consultations.