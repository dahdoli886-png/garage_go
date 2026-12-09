import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import '../theme/garage_theme.dart';

import '../models/service_review.dart';
import '../services/review_service.dart';

class CustomerServiceReview extends StatefulWidget {
  const CustomerServiceReview({
    super.key,
    required this.orderId,
    required this.received,
    required this.remotePickup,
  });

  final String orderId;
  final bool received;
  final bool remotePickup;

  @override
  State<CustomerServiceReview> createState() => _CustomerServiceReviewState();
}

class _CustomerServiceReviewState extends State<CustomerServiceReview> {
  final _service = ReviewService();
  late final _review = _service.watchOrderReview(widget.orderId);
  bool _busy = false;

  Future<void> _confirmReceipt() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _service.confirmReceipt(widget.orderId);
      if (!mounted) return;
      await _showRating();
    } catch (error) {
      if (!mounted) return;
      final key = error is ReviewException
          ? error.messageKey
          : 'review_save_failed';
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.tr(key))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _showRating() => showDialog<void>(
    context: context,
    builder: (_) => _RatingDialog(
      service: _service,
      orderId: widget.orderId,
      remotePickup: widget.remotePickup,
    ),
  );

  @override
  Widget build(BuildContext context) => Card(
    color: context.garageColors.surface,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Directionality(
        textDirection: context.locale.languageCode == 'ar'
            ? TextDirection.rtl
            : TextDirection.ltr,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              context.tr('review_service_title'),
              style: TextStyle(
                color: context.garageColors.textPrimary,
                fontSize: 18,
              ),
            ),
            const SizedBox(height: 8),
            if (!widget.received)
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: context.garageColors.accentFill,
                ),
                onPressed: _busy ? null : _confirmReceipt,
                child: Text(
                  context.tr(
                    _busy ? 'review_saving' : 'review_confirm_receipt',
                  ),
                ),
              )
            else
              StreamBuilder<ServiceReview?>(
                stream: _review,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Text(
                      context.tr('review_load_failed'),
                      style: TextStyle(
                        color: context.garageColors.textSecondary,
                      ),
                    );
                  }
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return Center(
                      child: CircularProgressIndicator(
                        color: context.garageColors.accent,
                      ),
                    );
                  }
                  final review = snapshot.data;
                  if (review != null) return _SubmittedReview(review: review);
                  return FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: context.garageColors.accentFill,
                    ),
                    onPressed: _busy ? null : _showRating,
                    child: Text(context.tr('review_rate_service')),
                  );
                },
              ),
          ],
        ),
      ),
    ),
  );
}

class _SubmittedReview extends StatelessWidget {
  const _SubmittedReview({required this.review});

  final ServiceReview review;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        context.tr('review_submitted_rating', args: [review.rating.toString()]),
        style: TextStyle(color: context.garageColors.accent),
      ),
      if (review.categories.isNotEmpty)
        Text(
          review.categories
              .map((category) => context.tr('review_category_${category.name}'))
              .join(' • '),
          style: TextStyle(color: context.garageColors.textSecondary),
        ),
      if (review.comment.isNotEmpty)
        Text(
          review.comment,
          style: TextStyle(color: context.garageColors.textSecondary),
        ),
    ],
  );
}

class _RatingDialog extends StatefulWidget {
  const _RatingDialog({
    required this.service,
    required this.orderId,
    required this.remotePickup,
  });

  final ReviewService service;
  final String orderId;
  final bool remotePickup;

  @override
  State<_RatingDialog> createState() => _RatingDialogState();
}

class _RatingDialogState extends State<_RatingDialog> {
  final _categories = <ReviewCategory>{};
  final _comment = TextEditingController();
  int _rating = 0;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) return;
    try {
      ReviewPolicy.validateFeedback(
        rating: _rating,
        categories: _categories,
        comment: _comment.text,
        remotePickup: widget.remotePickup,
      );
      setState(() {
        _saving = true;
        _error = null;
      });
      await widget.service.submit(
        orderId: widget.orderId,
        rating: _rating,
        categories: Set.of(_categories),
        comment: _comment.text,
      );
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = error is ReviewException
            ? error.messageKey
            : 'review_save_failed';
      });
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: AlertDialog(
      backgroundColor: context.garageColors.surface,
      scrollable: true,
      title: Text(
        context.tr('review_rate_service'),
        style: TextStyle(color: context.garageColors.textPrimary),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            children: [
              for (var star = 1; star <= 5; star++)
                IconButton(
                  tooltip: context.tr('review_star_$star'),
                  color: context.garageColors.accent,
                  iconSize: 32,
                  onPressed: _saving
                      ? null
                      : () => setState(() => _rating = star),
                  icon: Icon(star <= _rating ? Icons.star : Icons.star_border),
                ),
            ],
          ),
          Text(
            context.tr(
              _rating == 0 ? 'review_choose_stars' : 'review_star_$_rating',
            ),
            style: TextStyle(color: context.garageColors.textSecondary),
          ),
          const SizedBox(height: 12),
          Text(
            context.tr('review_feedback_title'),
            style: TextStyle(color: context.garageColors.textPrimary),
          ),
          Text(
            context.tr('review_feedback_hint'),
            style: TextStyle(color: context.garageColors.textSecondary),
          ),
          Wrap(
            spacing: 6,
            children: [
              for (final category in ReviewCategory.values)
                if (category != ReviewCategory.pickupDelivery ||
                    widget.remotePickup)
                  FilterChip(
                    label: Text(context.tr('review_category_${category.name}')),
                    selected: _categories.contains(category),
                    onSelected: _saving
                        ? null
                        : (selected) => setState(() {
                            if (selected) {
                              _categories.add(category);
                            } else {
                              _categories.remove(category);
                            }
                          }),
                  ),
            ],
          ),
          TextField(
            controller: _comment,
            enabled: !_saving,
            minLines: 2,
            maxLines: 4,
            style: TextStyle(color: context.garageColors.textPrimary),
            decoration: InputDecoration(
              labelText: context.tr('review_comment'),
              labelStyle: TextStyle(color: context.garageColors.textSecondary),
            ),
          ),
          if (_error case final key?)
            Text(
              context.tr(key),
              style: TextStyle(color: context.garageColors.accent),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: Text(context.tr('review_later')),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: context.garageColors.accentFill,
          ),
          onPressed: _saving ? null : _submit,
          child: Text(context.tr(_saving ? 'review_saving' : 'review_submit')),
        ),
      ],
    ),
  );
}
