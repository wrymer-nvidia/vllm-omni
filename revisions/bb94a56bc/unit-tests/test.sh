python -m pytest -o addopts= -q --disable-warnings tests/diffusion/test_result_pump.py tests/diffusion/test_request_chunk_ready.py \
  tests/diffusion/test_multiproc_shutdown_race.py tests/diffusion/test_ray_executor.py \
  tests/engine/test_orchestrator.py tests/engine/test_orchestrator_event_driven.py \
  tests/engine/test_orchestrator_error_handling.py tests/engine/test_orchestrator_legacy_dit_load_poll.py \
  tests/entrypoints/test_async_omni_output_fairness.py
