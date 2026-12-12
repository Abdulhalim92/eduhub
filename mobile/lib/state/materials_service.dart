import '../data/models/course_models.dart';
import '../data/models/material_content_models.dart';
import '../data/models/material_models.dart';
import '../data/repositories/edu_repository.dart';

/// Доступ к «Материалам» текущего центра: подставляет центр и токен сессии.
/// Кеша нет намеренно: список меняется после каждой правки, а страницы небольшие (по 10).
/// Если на сервере нет эндпоинта, методы бросают `ApiException.notAvailable`.
class MaterialsService {
  MaterialsService({
    required EduRepository Function() repo,
    required String Function() token,
    required int Function() centerId,
  })  : _repo = repo,
        _token = token,
        _centerId = centerId;

  final EduRepository Function() _repo;
  final String Function() _token;
  final int Function() _centerId;

  Future<ContentPage> page(ContentQuery q, {int page = 1, int pageSize = 10}) =>
      _repo().listContentPage(
          centerId: _centerId(),
          query: q,
          page: page,
          pageSize: pageSize,
          token: _token());

  Future<List<Topic>> topics({int? groupId}) => _repo()
      .listTopics(centerId: _centerId(), groupId: groupId, token: _token());

  Future<Topic> createTopic({
    required int groupId,
    required String title,
    String? lessonDate,
    int? lessonId,
    bool sequentialUnlock = false,
  }) =>
      _repo().createTopic(
          centerId: _centerId(),
          groupId: groupId,
          title: title,
          lessonDate: lessonDate,
          lessonId: lessonId,
          sequentialUnlock: sequentialUnlock,
          token: _token());

  Future<Topic> updateTopic(
    int topicId, {
    String? title,
    String? lessonDate,
    int? lessonId,
    bool clearLesson = false,
    bool? sequentialUnlock,
  }) =>
      _repo().updateTopic(
          centerId: _centerId(),
          topicId: topicId,
          title: title,
          lessonDate: lessonDate,
          lessonId: lessonId,
          clearLesson: clearLesson,
          sequentialUnlock: sequentialUnlock,
          token: _token());

  Future<Topic> copyTopicToGroup(int topicId, int targetGroupId) =>
      _repo().copyTopicToGroup(
          centerId: _centerId(),
          topicId: topicId,
          targetGroupId: targetGroupId,
          token: _token());

  Future<ContentItem> saveItem(ContentItem item) => _repo()
      .saveContentItem(centerId: _centerId(), item: item, token: _token());

  Future<ContentItem> updateQuizConfig(int itemId, QuizGroupConfig config) =>
      _repo().updateQuizGroupConfig(
        centerId: _centerId(),
        itemId: itemId,
        config: config,
        token: _token(),
      );

  Future<ContentItem> toggleQuizCopy(int itemId, bool asCopy) =>
      _repo().toggleQuizGroupCopy(
        centerId: _centerId(),
        itemId: itemId,
        asCopy: asCopy,
        token: _token(),
      );

  Future<ContentItem> setStatus(int itemId, PublishStatus status,
          {DateTime? openAt}) =>
      _repo().setContentStatus(
          centerId: _centerId(),
          itemId: itemId,
          status: status,
          openAt: openAt,
          token: _token());

  Future<ContentItem> duplicate(int itemId, String copySuffix) =>
      _repo().duplicateContentItem(
          centerId: _centerId(),
          itemId: itemId,
          copySuffix: copySuffix,
          token: _token());

  Future<MaterialDetail> detail(int itemId) => _repo().getMaterialContent(
      centerId: _centerId(), itemId: itemId, token: _token());

  Future<MaterialVersion> saveContent(int itemId, MaterialEdit edit) =>
      _repo().saveMaterialContent(
          centerId: _centerId(), itemId: itemId, edit: edit, token: _token());

  Future<List<MaterialVersion>> versions(int itemId) =>
      _repo().listMaterialVersions(
          centerId: _centerId(), itemId: itemId, token: _token());

  Future<MaterialVersion> restoreVersion(int itemId, int number) =>
      _repo().restoreMaterialVersion(
          centerId: _centerId(),
          itemId: itemId,
          versionNumber: number,
          token: _token());

  Future<List<AssignmentSubmission>> submissions(int itemId) =>
      _repo().listAssignmentSubmissions(
          centerId: _centerId(), itemId: itemId, token: _token());

  Future<List<AssignmentReviewItem>> pendingAssignmentReviews() => _repo()
      .listPendingAssignmentReviews(centerId: _centerId(), token: _token());

  Future<AssignmentSubmission> grade(int submissionId, int points,
      {String comment = ''}) async {
    final res = await _repo().gradeAssignmentSubmission(
      centerId: _centerId(),
      submissionId: submissionId,
      points: points,
      comment: comment,
      token: _token(),
    );
    return res;
  }
}
