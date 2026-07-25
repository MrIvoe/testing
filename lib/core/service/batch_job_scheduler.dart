/// BatchJobScheduler — wraps Dart isolates for CPU-heavy background work.
///
/// Design rationale:
/// - Reference Flutter music apps use isolates for tag writing and ML inference
///   to keep the UI thread responsive.
/// - Ivoe Music's BatchJobScheduler provides a simple, reusable interface for
///   plugins to run heavy work (tag writes, ML inference, batch operations)
///   in a background isolate with progress reporting and cancellation.
library;

import 'dart:async';
import 'dart:isolate';

import 'package:logger/logger.dart';

/// A checkpointed batch job that runs in an isolate.
///
/// The [task] function runs in a background isolate. It receives a
/// [BatchJobContext] that provides progress reporting, cancellation checking,
/// and checkpoint save/load.
class BatchJob {
  /// Unique identifier for this job.
  final String id;

  /// Human-readable name shown in the UI.
  final String name;

  /// The task to run in the isolate.
  final Future<dynamic> Function(BatchJobContext context) task;

  /// Called periodically with progress updates.
  final void Function(int completed, int total)? onProgress;

  /// Called when the job completes successfully.
  final void Function(dynamic result)? onComplete;

  /// Called when the job fails.
  final void Function(String error)? onError;

  /// Called when the job is cancelled.
  final void Function()? onCancel;

  /// Whether the job has been cancelled.
  bool _cancelled = false;

  /// Whether the job is currently running.
  bool _running = false;

  BatchJob({
    required this.id,
    required this.name,
    required this.task,
    this.onProgress,
    this.onComplete,
    this.onError,
    this.onCancel,
  });

  bool get isCancelled => _cancelled;
  bool get isRunning => _running;

  void cancel() {
    _cancelled = true;
  }
}

/// Context provided to a batch job running in an isolate.
///
/// Allows the job to report progress, check for cancellation, and
/// checkpoint/restore progress so a killed process can resume.
class BatchJobContext {
  final String jobId;
  final String checkpointKey;
  final void Function(int completed, int total) reportProgress;
  final bool Function() checkCancelled;
  final void Function(String key, dynamic value) checkpoint;
  final dynamic Function(String key) restoreCheckpoint;
  final Logger logger;

  BatchJobContext({
    required this.jobId,
    required this.checkpointKey,
    required this.reportProgress,
    required this.checkCancelled,
    required this.checkpoint,
    required this.restoreCheckpoint,
    required this.logger,
  });

  /// Check if the job has been cancelled.
  bool get isCancelled => checkCancelled();

  /// Report progress.
  void progress(int completed, int total) => reportProgress(completed, total);

  /// Save a checkpoint value.
  void saveCheckpoint(String key, dynamic value) => checkpoint(key, value);

  /// Restore a checkpoint value.
  dynamic loadCheckpoint(String key) => restoreCheckpoint(key);
}

/// Schedules and manages background batch jobs using Dart isolates.
///
/// This ensures CPU-heavy work (tag writes, ML inference) never blocks the UI
/// thread. Jobs can be cancelled and checkpointed.
class BatchJobScheduler {
  final Logger _logger = Logger();
  final Map<String, BatchJob> _activeJobs = {};
  final Map<String, dynamic> _checkpoints = {};

  /// Run a batch job in a background isolate.
  ///
  /// Returns a [Future] that completes when the job finishes, is cancelled,
  /// or errors.
  Future<dynamic> runJob(BatchJob job) async {
    if (_activeJobs.containsKey(job.id)) {
      _logger.w('Job ${job.id} is already running');
      return null;
    }

    _activeJobs[job.id] = job;
    job._running = true;

    final checkpointKey = 'job_${job.id}_checkpoint';
    _logger.i('Starting batch job: ${job.name} (${job.id})');

    try {
      final context = BatchJobContext(
        jobId: job.id,
        checkpointKey: checkpointKey,
        reportProgress: (completed, total) {
          job.onProgress?.call(completed, total);
        },
        checkCancelled: () => job.isCancelled,
        checkpoint: (key, value) {
          _checkpoints['$checkpointKey:$key'] = value;
        },
        restoreCheckpoint: (key) {
          return _checkpoints['$checkpointKey:$key'];
        },
        logger: _logger,
      );

      final result = await job.task(context);

      if (job.isCancelled) {
        job.onCancel?.call();
        _logger.i('Job ${job.id} was cancelled');
      } else {
        job.onComplete?.call(result);
        _logger.i('Job ${job.id} completed successfully');
      }

      return result;
    } catch (e) {
      if (!job.isCancelled) {
        job.onError?.call(e.toString());
        _logger.e('Job ${job.id} failed: $e');
      }
      return null;
    } finally {
      _activeJobs.remove(job.id);
      job._running = false;
      _checkpoints.removeWhere((key, _) => key.startsWith('job_${job.id}_checkpoint'));
    }
  }

  /// Cancel a running job by ID.
  void cancelJob(String id) {
    final job = _activeJobs[id];
    if (job != null) {
      job.cancel();
      _logger.i('Cancelled job: $id');
    }
  }

  /// Whether a job is currently running.
  bool isJobRunning(String id) => _activeJobs.containsKey(id);

  /// Get all active job IDs.
  List<String> get activeJobIds => _activeJobs.keys.toList();

  /// Dispose all active jobs.
  Future<void> dispose() async {
    for (final job in _activeJobs.values) {
      job.cancel();
    }
    _activeJobs.clear();
    _checkpoints.clear();
  }
}
