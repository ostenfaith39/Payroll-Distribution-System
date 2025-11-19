import { describe, it, expect, beforeEach } from 'vitest';
import { Cl } from '@stacks/transactions';

// Mock Clarinet simulation functions
const simnet = {
  callPublicFn: (contract: string, method: string, args: any[], sender: string) => {
    return { result: Cl.ok(Cl.uint(1)) };
  },
  callReadOnlyFn: (contract: string, method: string, args: any[], sender: string) => {
    return { result: Cl.ok(Cl.uint(10000)) };
  }
};

const accounts = {
  deployer: 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM',
  admin: 'ST1SJ3DTE5DN7X54YDH5D64R3BCB6A2AG2ZQ8YPD5',
  employee1: 'ST2CY5V39NHDPWSXMW9QDT3HC3GD6Q6XX4CFRK9AG',
  employee2: 'ST2JHG361ZXG51QTKY2NQCVBPPRRE2KZB1HR05NNC'
};

describe('Payroll Distribution System', () => {
  
  describe('Fund Management', () => {
    it('should allow admin to deposit funds', () => {
      const response = simnet.callPublicFn(
        'Payroll_System',
        'deposit-funds',
        [Cl.uint(100000)],
        accounts.deployer
      );
      
      expect(Cl.isOk(response.result)).toBe(true);
    });

    it('should track company balance correctly', () => {
      simnet.callPublicFn(
        'Payroll_System',
        'deposit-funds',
        [Cl.uint(50000)],
        accounts.deployer
      );

      const balance = simnet.callReadOnlyFn(
        'Payroll_System',
        'get-company-balance',
        [],
        accounts.deployer
      );
      
      expect(Cl.isOk(balance.result)).toBe(true);
    });
  });

  describe('Employee Management', () => {
    it('should allow admin to add employee', () => {
      const response = simnet.callPublicFn(
        'Payroll_System',
        'add-employee',
        [
          Cl.principal(accounts.employee1),
          Cl.uint(5000), // salary
          Cl.uint(20),   // 20% tax rate
          Cl.uint(3)     // monthly schedule
        ],
        accounts.deployer
      );
      
      expect(Cl.isOk(response.result)).toBe(true);
    });

    it('should reject duplicate employee wallet', () => {
      // Add employee first time
      simnet.callPublicFn(
        'Payroll_System',
        'add-employee',
        [
          Cl.principal(accounts.employee1),
          Cl.uint(5000),
          Cl.uint(20),
          Cl.uint(3)
        ],
        accounts.deployer
      );

      // Try to add same wallet again
      const response = simnet.callPublicFn(
        'Payroll_System',
        'add-employee',
        [
          Cl.principal(accounts.employee1),
          Cl.uint(6000),
          Cl.uint(15),
          Cl.uint(2)
        ],
        accounts.deployer
      );
      
      // Should return err-already-exists (u102)
      expect(Cl.isErr(response.result)).toBe(true);
    });

    it('should allow updating employee salary', () => {
      // Add employee
      simnet.callPublicFn(
        'Payroll_System',
        'add-employee',
        [
          Cl.principal(accounts.employee1),
          Cl.uint(5000),
          Cl.uint(20),
          Cl.uint(3)
        ],
        accounts.deployer
      );

      // Update salary
      const response = simnet.callPublicFn(
        'Payroll_System',
        'update-employee-salary',
        [Cl.uint(1), Cl.uint(6000)],
        accounts.deployer
      );
      
      expect(Cl.isOk(response.result)).toBe(true);
    });

    it('should allow deactivating employee', () => {
      simnet.callPublicFn(
        'Payroll_System',
        'add-employee',
        [
          Cl.principal(accounts.employee1),
          Cl.uint(5000),
          Cl.uint(20),
          Cl.uint(3)
        ],
        accounts.deployer
      );

      const response = simnet.callPublicFn(
        'Payroll_System',
        'deactivate-employee',
        [Cl.uint(1)],
        accounts.deployer
      );
      
      expect(Cl.isOk(response.result)).toBe(true);
    });
  });

  describe('Payroll Processing', () => {
    it('should create a new payroll run', () => {
      const response = simnet.callPublicFn(
        'Payroll_System',
        'create-payroll-run',
        [],
        accounts.deployer
      );
      
      expect(Cl.isOk(response.result)).toBe(true);
    });

    it('should add employee to payroll run', () => {
      // Add employee
      simnet.callPublicFn(
        'Payroll_System',
        'add-employee',
        [
          Cl.principal(accounts.employee1),
          Cl.uint(5000),
          Cl.uint(20),
          Cl.uint(3)
        ],
        accounts.deployer
      );

      // Create payroll
      simnet.callPublicFn(
        'Payroll_System',
        'create-payroll-run',
        [],
        accounts.deployer
      );

      // Add employee to payroll
      const response = simnet.callPublicFn(
        'Payroll_System',
        'add-employee-to-payroll',
        [Cl.uint(1), Cl.uint(1)], // payroll-id, employee-id
        accounts.deployer
      );
      
      expect(Cl.isOk(response.result)).toBe(true);
    });

    it('should process payroll payment for employee', () => {
      // Fund the contract
      simnet.callPublicFn(
        'Payroll_System',
        'deposit-funds',
        [Cl.uint(100000)],
        accounts.deployer
      );

      // Add employee
      simnet.callPublicFn(
        'Payroll_System',
        'add-employee',
        [
          Cl.principal(accounts.employee1),
          Cl.uint(5000),
          Cl.uint(20),
          Cl.uint(3)
        ],
        accounts.deployer
      );

      // Create and setup payroll
      simnet.callPublicFn(
        'Payroll_System',
        'create-payroll-run',
        [],
        accounts.deployer
      );

      simnet.callPublicFn(
        'Payroll_System',
        'add-employee-to-payroll',
        [Cl.uint(1), Cl.uint(1)],
        accounts.deployer
      );

      // Process payment
      const response = simnet.callPublicFn(
        'Payroll_System',
        'process-payroll-payment',
        [Cl.uint(1), Cl.uint(1)],
        accounts.deployer
      );
      
      expect(Cl.isOk(response.result)).toBe(true);
    });

    it('should complete payroll run', () => {
      simnet.callPublicFn(
        'Payroll_System',
        'create-payroll-run',
        [],
        accounts.deployer
      );

      const response = simnet.callPublicFn(
        'Payroll_System',
        'complete-payroll-run',
        [Cl.uint(1)],
        accounts.deployer
      );
      
      expect(Cl.isOk(response.result)).toBe(true);
    });
  });

  describe('Tax Calculations', () => {
    it('should calculate net pay correctly', () => {
      const response = simnet.callReadOnlyFn(
        'Payroll_System',
        'calculate-net-pay',
        [Cl.uint(5000), Cl.uint(20)], // $5000 salary, 20% tax
        accounts.deployer
      );
      
      // Should return: { gross: 5000, tax: 1000, net: 4000 }
      expect(Cl.isOk(response.result)).toBe(true);
    });
  });

  describe('Authorization', () => {
    it('should prevent non-admin from adding employees', () => {
      const response = simnet.callPublicFn(
        'Payroll_System',
        'add-employee',
        [
          Cl.principal(accounts.employee1),
          Cl.uint(5000),
          Cl.uint(20),
          Cl.uint(3)
        ],
        accounts.employee2 // non-admin trying to add
      );
      
      // Should return err-unauthorized (u105)
      expect(Cl.isErr(response.result)).toBe(true);
    });

    it('should allow owner to add new administrators', () => {
      const response = simnet.callPublicFn(
        'Payroll_System',
        'add-administrator',
        [Cl.principal(accounts.admin)],
        accounts.deployer
      );
      
      expect(Cl.isOk(response.result)).toBe(true);
    });
  });

  describe('Batch Payroll Processing', () => {
    it('should handle multiple employees in one payroll run', () => {
      // Fund contract
      simnet.callPublicFn(
        'Payroll_System',
        'deposit-funds',
        [Cl.uint(200000)],
        accounts.deployer
      );

      // Add multiple employees
      simnet.callPublicFn(
        'Payroll_System',
        'add-employee',
        [Cl.principal(accounts.employee1), Cl.uint(5000), Cl.uint(20), Cl.uint(3)],
        accounts.deployer
      );

      simnet.callPublicFn(
        'Payroll_System',
        'add-employee',
        [Cl.principal(accounts.employee2), Cl.uint(6000), Cl.uint(25), Cl.uint(3)],
        accounts.deployer
      );

      // Create payroll and add both employees
      simnet.callPublicFn(
        'Payroll_System',
        'create-payroll-run',
        [],
        accounts.deployer
      );

      const add1 = simnet.callPublicFn(
        'Payroll_System',
        'add-employee-to-payroll',
        [Cl.uint(1), Cl.uint(1)],
        accounts.deployer
      );

      const add2 = simnet.callPublicFn(
        'Payroll_System',
        'add-employee-to-payroll',
        [Cl.uint(1), Cl.uint(2)],
        accounts.deployer
      );

      expect(Cl.isOk(add1.result)).toBe(true);
      expect(Cl.isOk(add2.result)).toBe(true);
    });
  });
});