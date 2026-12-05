package server

import (
	"context"
	"sync"
	"time"

	"github.com/google/uuid"
)

const (
	defaultAIWorkers      = 16
	defaultAIQueueSize    = 128
	defaultAIPerTenantCap = 4
)

type aiTask struct {
	tenantID uuid.UUID
	run      func()
}

// aiWorkerPool bounds asynchronous AI reply execution with a fixed number of
// global workers, a bounded pending queue, and a per-tenant concurrency cap.
// When capacity is exhausted, new submissions are dropped gracefully instead of
// spawning unbounded goroutines.
type aiWorkerPool struct {
	maxWorkers   int
	maxPerTenant int
	queue        chan aiTask

	startOnce sync.Once
	mu        sync.Mutex
	inFlight  map[uuid.UUID]int
}

// newAIWorkerPool creates a bounded worker pool with the specified worker
// count, queue capacity, and per-tenant concurrency limit.
func newAIWorkerPool(maxWorkers, queueSize, maxPerTenant int) *aiWorkerPool {
	if maxWorkers < 1 {
		maxWorkers = defaultAIWorkers
	}
	if queueSize < 1 {
		queueSize = defaultAIQueueSize
	}
	if maxPerTenant < 1 {
		maxPerTenant = defaultAIPerTenantCap
	}
	return &aiWorkerPool{
		maxWorkers:   maxWorkers,
		maxPerTenant: maxPerTenant,
		queue:        make(chan aiTask, queueSize),
		inFlight:     make(map[uuid.UUID]int),
	}
}

var defaultAIReplyPool = newAIWorkerPool(defaultAIWorkers, defaultAIQueueSize, defaultAIPerTenantCap)

func (p *aiWorkerPool) ensureStarted() {
	p.startOnce.Do(func() {
		for i := 0; i < p.maxWorkers; i++ {
			go p.worker()
		}
	})
}

func (p *aiWorkerPool) worker() {
	for task := range p.queue {
		p.execute(task)
	}
}

func (p *aiWorkerPool) execute(task aiTask) {
	defer p.releaseTenant(task.tenantID)
	defer func() {
		_ = recover()
	}()
	if task.run != nil {
		task.run()
	}
}

func (p *aiWorkerPool) releaseTenant(tenantID uuid.UUID) {
	p.mu.Lock()
	defer p.mu.Unlock()
	if count := p.inFlight[tenantID]; count <= 1 {
		delete(p.inFlight, tenantID)
	} else {
		p.inFlight[tenantID] = count - 1
	}
}

// Submit schedules fn for asynchronous execution under tenantID. It returns
// false without blocking when either the per-tenant limit or the global queue
// capacity is reached.
func (p *aiWorkerPool) Submit(tenantID uuid.UUID, fn func()) bool {
	if p == nil || fn == nil {
		return false
	}
	p.ensureStarted()

	p.mu.Lock()
	if p.inFlight[tenantID] >= p.maxPerTenant {
		p.mu.Unlock()
		return false
	}
	p.inFlight[tenantID]++
	p.mu.Unlock()

	select {
	case p.queue <- aiTask{tenantID: tenantID, run: fn}:
		return true
	default:
		p.releaseTenant(tenantID)
		return false
	}
}

// enqueueAIAsyncReply submits an asynchronous automation/AI reply task to the
// bounded worker pool. It detaches cancellation from the inbound HTTP request
// while enforcing a per-reply timeout, and drops gracefully under backpressure.
func (a *API) enqueueAIAsyncReply(ctx context.Context, tenantID, conversationID uuid.UUID, view messageView) bool {
	aiCtxBase := context.WithoutCancel(ctx)
	accepted := defaultAIReplyPool.Submit(tenantID, func() {
		timeout := time.Duration(a.cfg.AI.TimeoutSeconds+5) * time.Second
		if timeout < 30*time.Second {
			timeout = 30 * time.Second
		}
		aiCtx, cancel := context.WithTimeout(aiCtxBase, timeout)
		defer cancel()
		if !a.maybeAutomationReply(aiCtx, tenantID, conversationID, view) {
			a.maybeAIReply(aiCtx, tenantID, conversationID, view)
		}
	})
	if !accepted {
		if a.logger != nil {
			a.logger.Warn("ai async reply dropped due to backpressure", "tenant", tenantID, "conversation", conversationID)
		}
		return false
	}
	aiAsyncStartedTotal.Add(1)
	return true
}
