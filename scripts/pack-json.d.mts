export interface PackedTarballInfo {
  name: string;
  filename: string;
  files: Array<{ path: string; size: number }>;
  version?: unknown;
  [key: string]: unknown;
}

export declare function parseSinglePackResult(
  output: string,
  expectedName: string,
): PackedTarballInfo;
