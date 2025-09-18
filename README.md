# Patient Referral Contract System 🗂️

A blockchain-based system for secure and verified patient transfers between hospitals using smart contracts on the Stacks blockchain.

## Overview

The Patient Referral Contract system (Refermed) enables hospitals to securely transfer patient information and referrals through a decentralized, transparent, and verifiable process. The system ensures data integrity, authorization, and comprehensive audit trails for all patient transfers between healthcare institutions.

## Features

### Core Referral System
- **Verified Hospital Registration**: Only authorized hospitals can participate in the referral network
- **Secure Patient Referrals**: Encrypted and verified transfer of patient information
- **Multi-step Approval Process**: Requiring authorization from both referring and receiving hospitals
- **Real-time Status Tracking**: Complete visibility into referral status and progress
- **Comprehensive Audit Trail**: Immutable record of all referral activities

### Hospital Management
- **Hospital Authorization**: Admin-controlled registration and verification of healthcare institutions
- **Specialist Verification**: Tracking of medical specialists and their qualifications
- **Capacity Management**: Real-time monitoring of hospital bed availability and resources
- **Emergency Override**: Special handling for urgent medical situations

## System Architecture

### Contracts
1. **referral-core.clar** - Main referral processing logic and patient transfer management
2. **hospital-registry.clar** - Hospital registration, verification, and management system

### Key Components
- Hospital registration and verification system
- Patient referral creation and management
- Multi-party authorization workflow
- Medical specialist tracking and verification
- Emergency referral handling
- Comprehensive activity logging

## Referral Process Flow

1. **Hospital Registration**: Healthcare institutions register and get verified in the system
2. **Referral Creation**: Referring hospital initiates a patient transfer request
3. **Specialist Assignment**: Appropriate medical specialist is assigned to the case
4. **Receiving Hospital Review**: Target hospital reviews and approves/rejects the referral
5. **Transfer Completion**: Patient information is securely transferred upon approval
6. **Status Updates**: Real-time updates throughout the entire process

## Security Features

- **Multi-signature Authorization**: Requires approval from multiple parties for sensitive operations
- **Role-based Access Control**: Different permission levels for various healthcare roles
- **Data Encryption**: Patient information is encrypted and stored securely
- **Audit Compliance**: Complete logging for regulatory compliance and quality assurance
- **Emergency Protocols**: Special handling procedures for urgent medical situations

## Technical Specifications

### Hospital Registry
- Hospital identification and verification
- License and accreditation tracking
- Specialist roster management
- Capacity and resource monitoring

### Referral Management
- Patient transfer request processing
- Medical urgency classification
- Specialist matching algorithms
- Transfer status tracking
- Billing and insurance coordination

## Getting Started

### Prerequisites
- Clarinet CLI installed
- Stacks blockchain development environment
- Node.js and npm for testing
- Access to authorized hospital credentials

### Installation
```bash
git clone [repository-url]
cd patient-referral-contract
npm install
```

### Testing
```bash
clarinet check
npm test
```

### Deployment
Deploy contracts to testnet/mainnet using Clarinet deployment scripts with proper hospital authorization.

## Usage Examples

### Register Hospital
```clarity
(contract-call? .hospital-registry register-hospital hospital-id hospital-name license-number)
```

### Create Patient Referral
```clarity
(contract-call? .referral-core create-referral patient-id referring-hospital receiving-hospital urgency-level)
```

### Approve Referral Transfer
```clarity
(contract-call? .referral-core approve-referral referral-id specialist-id)
```

### Check Referral Status
```clarity
(contract-call? .referral-core get-referral-status referral-id)
```

## Data Privacy & Compliance

This system is designed with healthcare data privacy regulations in mind:
- **HIPAA Compliance**: Patient data handling follows healthcare privacy standards
- **Consent Management**: Patient consent tracking and verification
- **Data Minimization**: Only necessary information is stored and transferred
- **Access Logging**: Complete audit trail for data access and modifications

## Emergency Procedures

The system includes special protocols for medical emergencies:
- **Priority Referrals**: Expedited processing for urgent cases
- **Emergency Override**: Administrative controls for critical situations
- **24/7 Availability**: System designed for continuous operation
- **Backup Procedures**: Redundancy and fail-safe mechanisms

## Quality Assurance

- **Medical Standards Compliance**: Adherence to healthcare industry standards
- **Continuous Monitoring**: System health and performance tracking
- **Regular Audits**: Periodic review of system operations and compliance
- **Feedback Integration**: Continuous improvement based on user feedback

## Contributing

This project follows healthcare software development best practices. All contributions must comply with medical data privacy regulations and undergo thorough security review.

## License

Healthcare Industry Standard License - See LICENSE file for details

## Support

For technical support or medical emergency assistance, please contact the system administrators through the designated healthcare channels.

---

*This system is designed to improve patient care coordination while maintaining the highest standards of data security and privacy.*
