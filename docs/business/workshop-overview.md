# Workshop Overview: Truck Repair Business Digitization

## 1. Business Summary
This project models a small-scale auto repair workshop specializing in truck repair. The workshop is currently operated by a single owner (mechanic), who handles all aspects of the business including:
* Customer interaction
* Diagnosis
* Repair work
* Material purchasing
* Payment handling

**Goal:** Digitize and standardize operations to support future scaling, including multiple workers, concurrent jobs, and better financial tracking.

## 2. Services Provided
The workshop provides repair and maintenance services for trucks, including but not limited to:
* **Body repair:** Fixing damaged or perforated truck beds.
* **Welding and metal work**
* **Painting**
* **General mechanical fixes**
* **Custom repair work** depending on customer needs.

*Note: Repairs are often non-standardized; pricing is not fixed upfront, and the scope can change during execution.*

## 3. Current Operation Model (Single-Person Workflow)
The current workflow is informal and experience-driven:
1.  **Intake:** Customer drives vehicle to workshop and describes the issue.
2.  **Inspection:** Owner inspects and confirms the work.
3.  **Estimation:** Price is usually not fixed; only estimated if asked.
4.  **Execution:** Owner performs repair and may leave to purchase materials as needed.
5.  **Quality Control:** Customer checks the result; adjustments are made if needed.
6.  **Payment:** Handled via cash or bank transfer. Trusted customers may pay later (debt).

## 4. Key Characteristics of the Business
### 4.1 Highly Manual Operations
* No software system or structured record of jobs.
* Relies entirely on memory and experience.

### 4.2 Flexible but Unstructured Pricing
* Final cost depends on actual materials used and additional work discovered during repair.

### 4.3 On-Demand Material Procurement
* Materials (metal sheets, paint, welding materials) are not pre-stocked; purchased per job.

### 4.4 Customer Trust-Based Transactions
* Deferred payments allowed for familiar customers based on known identity like phone or address.

### 4.5 Single Point of Responsibility
* The owner acts as receptionist, technician, purchaser, and accountant, creating a bottleneck.

## 5. Target Future State
The system aims to transform the workshop into a scalable operation:
* Support multiple workers and simultaneous jobs.
* Track all repair jobs as structured records.
* Monitor materials and costs per job.
* Manage customer history and debts.
* Standardize workflow from intake to payment.

## 6. Core Concept for System Design
The central concept is: **Each vehicle repair is treated as a "Job"**.

A **Job** will include:
* Customer information & Vehicle details.
* Problem description & Work performed.
* Materials used & Total cost.
* Payment status.

## 7. Goals of Digitization
* Reduce reliance on memory.
* Improve transparency in pricing and prevent financial leakage.
* Enable scaling to multiple workers.
* Maintain service flexibility while adding structure.

## 8. Constraints & Considerations
* **Usability:** Users may not be tech-savvy; the system must be simple and fast.
* **Efficiency:** Input steps should be minimal.
* **Flexibility:** Must support real-world scenarios and not be overly rigid.