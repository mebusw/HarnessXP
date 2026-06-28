// src/types.ts
//
// The Task type, derived from
// ../../orchestrator/.openspec/shared/openapi.yaml. In a real
// project you'd codegen this from the OpenAPI file (e.g. with
// `openapi-typescript`); for the demo we hand-write it.

export type TaskStatus = 'PROPOSED' | 'IN_PROGRESS' | 'REVIEWED' | 'MERGED';

export interface Task {
  id: string;
  title: string;
  status: TaskStatus;
  createdAt: string; // ISO 8601
}
