import { DynamoDBClient } from '@aws-sdk/client-dynamodb';
import {
  DeleteCommand,
  DynamoDBDocumentClient,
  GetCommand,
  PutCommand,
  QueryCommand,
  UpdateCommand,
} from '@aws-sdk/lib-dynamodb';

const doc = DynamoDBDocumentClient.from(new DynamoDBClient({}), {
  marshallOptions: { removeUndefinedValues: true },
});

// Table layout: partition key userId, sort key photoId (time-sortable id),
// so one Query returns a user's photos newest first.

export async function createPhoto(table, photo) {
  await doc.send(
    new PutCommand({
      TableName: table,
      Item: photo,
      ConditionExpression: 'attribute_not_exists(photoId)',
    }),
  );
}

export async function listPhotos(table, userId, limit) {
  const out = await doc.send(
    new QueryCommand({
      TableName: table,
      KeyConditionExpression: 'userId = :u',
      ExpressionAttributeValues: { ':u': userId },
      ScanIndexForward: false,
      Limit: limit,
    }),
  );
  return out.Items || [];
}

export async function getPhoto(table, userId, photoId) {
  const out = await doc.send(new GetCommand({ TableName: table, Key: { userId, photoId } }));
  return out.Item;
}

export async function deletePhoto(table, userId, photoId) {
  await doc.send(new DeleteCommand({ TableName: table, Key: { userId, photoId } }));
}

// Called by the GCP thumbnail function (through the signed callback) once the
// thumbnail exists. Only updates a record that is still there.
export async function markProcessed(table, userId, photoId, result) {
  const fields = { ...result, processedAt: new Date().toISOString() };
  const names = {};
  const values = {};
  const sets = [];
  for (const [key, value] of Object.entries(fields)) {
    if (value === undefined) continue;
    names[`#${key}`] = key;
    values[`:${key}`] = value;
    sets.push(`#${key} = :${key}`);
  }
  await doc.send(
    new UpdateCommand({
      TableName: table,
      Key: { userId, photoId },
      ConditionExpression: 'attribute_exists(photoId)',
      UpdateExpression: `SET ${sets.join(', ')}`,
      ExpressionAttributeNames: names,
      ExpressionAttributeValues: values,
    }),
  );
}
