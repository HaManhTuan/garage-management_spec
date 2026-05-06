# Scaled Workflow (To-Be)

## 1. Overview

This document defines the **target scalable workflow** for the garage workshop.

The workflow is redesigned to:

* support multiple workers
* handle multiple concurrent jobs
* ensure data tracking and operational clarity

All operations are structured around the concept of a **Job**.

---

## 2. Core Concept

> Each repair request is managed as a **Job**

A Job contains:

* customer information
* vehicle information
* problem description
* work plan
* materials used
* total cost
* payment status
* assigned workers

---

## 3. Main Workflow

### Step 1: Job Creation (Reception)

* Create a new Job when a customer arrives

Required information:

* customer name
* phone number
* vehicle plate number
* vehicle type
* problem description

System assigns:

* Job ID
* timestamp

---

### Step 2: Initial Inspection & Estimation

* A technician or owner inspects the vehicle

Define:

* expected work items
* required materials (estimated)
* estimated cost

---

### Step 3: Price Confirmation

* Provide estimated price to customer

Includes:

* labor cost (estimated)
* material cost (estimated)
* total estimate

Important:

* Clearly state that additional costs may occur
* Customer approval is required before proceeding

---

### Step 4: Job Planning & Assignment

* Assign job to one or more workers

Define:

* who is responsible
* task breakdown (if needed)
* priority level

---

### Step 5: Repair Execution

Workers perform the repair

During execution:

* record work done
* record materials used (actual)

---

### Step 6: Change Handling (If Required)

If new issues are discovered:

* update job scope
* update estimated cost
* notify customer for approval (if significant)

---

### Step 7: Quality Check (QC)

* Verify that work is completed correctly

Includes:

* internal check
* customer validation

If issues found:

* return to repair step

---

### Step 8: Job Completion

* Mark job as completed after customer acceptance

---

### Step 9: Payment Processing

Calculate final cost:

* total labor
* total materials

Payment options:

* full payment
* partial payment (debt)

---

### Step 10: Debt Tracking

If not fully paid:

* record remaining amount
* record due date (optional)

---

### Step 11: Job Closure & History

* Store job data for future reference

Includes:

* repair history
* customer history
* cost breakdown

---

## 4. Job Status Flow

A job progresses through the following states:

1. Created
2. Estimated
3. Approved
4. In Progress
5. Pending QC
6. Completed
7. Closed

Optional states:

* On Hold
* Cancelled

---

## 5. Role Separation

Even if initially handled by one person, the workflow supports multiple roles:

* Reception:

  * create job
  * collect information

* Technician:

  * inspect
  * repair
  * update work logs

* Manager:

  * approve pricing
  * handle payment
  * manage debt

---

## 6. Material Management

* Materials are tracked per job
* Each material includes:

  * name
  * quantity
  * cost

Materials may still be purchased on demand, but must be recorded.

---

## 7. Parallel Job Handling

The system must support:

* multiple jobs active at the same time
* different workers working on different jobs

---

## 8. Transparency & Traceability

For each job, the system must allow tracking of:

* who did what
* what materials were used
* how cost was calculated
* payment status

---

## 9. Key Improvements Over Current Workflow

* Structured job tracking
* Clear pricing communication
* Material usage tracking
* Multi-worker support
* Debt management
* Historical data storage

---

## 10. Constraints & Design Principles

* Keep workflow simple for non-technical users
* Minimize required input steps
* Allow flexibility in repair process
* Do not over-restrict real-world operations

---
